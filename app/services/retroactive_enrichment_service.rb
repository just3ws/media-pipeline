# frozen_string_literal: true

require "open3"
require "fileutils"

# Retroactively enriches media assets that were uploaded with missing transcripts
# or raw filenames as titles:
# 1. Finds the master video in cloud/local archive
# 2. Extracts 16kHz WAV and runs ztranscribe
# 3. Synthesizes canonical title and rich description
# 4. Updates YouTube video title, description, and WebVTT captions
# 5. Syncs transcript dossier and video_assets entry to just3ws.github.io
class RetroactiveEnrichmentService
  class << self
    def enrich_asset!(asset, client: YoutubeClient.new)
      target = asset.media_target
      target_slug = target&.slug || "ramblin-amblin"
      archive_month = (asset.recorded_at || Time.current).strftime("%Y-%m")
      candidates = PipelineConfigService.intake_roots.flat_map do |base|
        [
          File.join(base, target_slug, "processed", archive_month, asset.filename),
          File.join(base, target_slug, "pending", asset.filename)
        ]
      end + [asset.file_path]
      file_path = candidates.compact.find { |p| File.exist?(p) }
      return unless (file_path || asset.transcript_text.present?) && asset.video_id.present?

      Rails.logger.info("[RetroactiveEnrichmentService] Enriching #{asset.filename} (#{asset.video_id})...")

      # 1. Extract audio & transcribe if transcript is missing
      job = ProcessMediaAssetJob.new
      stt = { text: asset.transcript_text, vtt: asset.transcript_vtt }

      if file_path && (stt[:text].blank? || stt[:text].split.size < VideoTitleCurationService::MINIMUM_TRANSCRIPT_WORDS)
        wav = job.send(:extract_audio, file_path)
        stt = job.send(:transcribe_audio, wav, target)
        FileUtils.rm_f(wav)
        scratch_dir = File.dirname(wav)
        FileUtils.rm_rf(scratch_dir) if Dir.exist?(scratch_dir)
      end

      # 2. Prefer persisted recording time so retries do not inherit cloud file mtime drift.
      rec_time = asset.recorded_at || VideoMetadataExtractor.new(file_path).send(:parse_time, nil) || asset.created_at || Time.current
      date_human = rec_time.strftime("%B %-d, %Y")

      # 3. Preserve human titles and require evidence for generated titles.
      title_review_pending = VideoTitleCurationService.awaiting_human_review?(asset)
      human_title = !title_review_pending && asset.title.present? && !asset.title.start_with?("VID_") &&
                    (!VideoTitleGenerator.generated_title?(asset.title, series_name: target.series_name) ||
                     VideoTitleCurationService.human_approved_title?(asset))
      title_review = if human_title
        asset.sidecar_data.to_h.dig("title_review").to_h.presence || { "status" => "approved", "source" => "database" }
      elsif title_review_pending
        asset.sidecar_data.to_h.dig("title_review").to_h
      else
        result = VideoTitleCurationService.curate(
          transcript: stt[:text],
          series_name: target.series_name,
          recorded_at: rec_time,
          context: [asset.description, target.publication_context,
                    *asset.sidecar_data.to_h.values_at("notes", "prompt", :notes, :prompt)].compact_blank.join("\n\n"),
          asset_id: asset.id
        )
        { "status" => result.status, "source" => result.source, "reason" => result.reason }.compact.tap do |review|
          review["candidate"] = result.title if result.title
        end
      end
      title = if human_title
        asset.title
      else
        title_review["candidate"] || asset.title.presence || VideoTitleGenerator.review_title(series_name: target.series_name, recorded_at: rec_time)
      end

      # 4. Synthesize rich description
      desc_parts = [target.description_template.strip]
      snippet = stt[:text].to_s.strip.split("\n").first(4).join(" ")
      desc_parts << "\nSpoken Overview:\n\"#{snippet[0..300]}...\"" if snippet.present?
      desc_parts << "\nRecorded: #{date_human}"
      desc = desc_parts.join("\n\n").gsub(/[<>]/, "").strip.slice(0, 5000)

      if title_review["status"] == "review_required"
        asset.update!(title: title, description: desc, transcript_text: stt[:text], transcript_vtt: stt[:vtt],
                      recorded_at: rec_time,
                      sidecar_data: asset.sidecar_data.to_h.deep_dup.merge("title_review" => title_review))
        asset.record_event!("title_review_required", from_status: asset.status, to_status: asset.status, details: title_review)
        return asset
      end

      # 5. Update YouTube video snippet
      payload = {
        "snippet" => {
          "title" => title,
          "description" => desc,
          "categoryId" => target.category_id || "28",
          "defaultAudioLanguage" => target.default_audio_language
        }.compact
      }
      client.update_video(asset.video_id, payload)
      Rails.logger.info("[RetroactiveEnrichmentService] Updated YouTube title to \"#{title}\"")

      # 6. Upload WebVTT captions if available
      if stt[:vtt].present?
        begin
          client.upload_caption(asset.video_id, stt[:vtt])
          Rails.logger.info("[RetroactiveEnrichmentService] Uploaded WebVTT captions for #{asset.video_id}")
        rescue StandardError => e
          Rails.logger.warn("[RetroactiveEnrichmentService] Captions upload skipped: #{e.message}")
        end
      end

      # 7. Update database record
      asset.update!(
        title: title,
        description: desc,
        transcript_text: stt[:text],
        transcript_vtt: stt[:vtt],
        recorded_at: rec_time,
        sidecar_data: asset.sidecar_data.to_h.deep_dup.merge("title_review" => title_review)
      )
      if title_review["status"] == "review_required"
        asset.record_event!("title_review_required", from_status: asset.status, to_status: asset.status, details: title_review)
      end

      # 8. Sync to canonical static site knowledge system
      SiteSyncService.sync_asset!(asset)
      Rails.logger.info("[RetroactiveEnrichmentService] Completed enrichment for #{asset.id}")
      asset
    end
  end
end
