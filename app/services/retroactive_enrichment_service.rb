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
  PROCESSED_ARCHIVE_DIR = File.expand_path("~/Library/CloudStorage/GoogleDrive-mike@just3ws.com/My Drive/Media Intake/whoistechcmty/ramblin-amblin/processed/2026-10")

  class << self
    def enrich_asset!(asset, client: YoutubeClient.new)
      target = asset.media_target
      candidates = [
        File.join(PROCESSED_ARCHIVE_DIR, asset.filename),
        File.expand_path("~/Library/CloudStorage/GoogleDrive-mike@just3ws.com/My Drive/Media Intake/whoistechcmty/ramblin-amblin/pending/#{asset.filename}"),
        File.expand_path("~/.local/var/media_intake/whoistechcmty/ramblin-amblin/pending/#{asset.filename}"),
        asset.file_path
      ].compact
      file_path = candidates.find { |p| File.exist?(p) }
      return unless file_path && asset.video_id.present?

      Rails.logger.info("[RetroactiveEnrichmentService] Enriching #{asset.filename} (#{asset.video_id})...")

      # 1. Extract audio & transcribe if transcript is missing
      job = ProcessMediaAssetJob.new
      stt = { text: asset.transcript_text, vtt: asset.transcript_vtt }

      if stt[:text].blank?
        wav = job.send(:extract_audio, file_path)
        stt = job.send(:transcribe_audio, wav, target)
        FileUtils.rm_f(wav)
        scratch_dir = File.dirname(wav)
        FileUtils.rm_rf(scratch_dir) if Dir.exist?(scratch_dir)
      end

      # 2. Parse recording date from filename or EXIF
      rec_time = VideoMetadataExtractor.new(file_path).send(:parse_time, nil) || asset.recorded_at || Time.now
      date_str = rec_time.strftime("%Y-%m-%d")
      date_human = rec_time.strftime("%B %-d, %Y")

      # 3. Synthesize canonical title
      hook = VideoMetadataExtractor.extract_hook_from_text(stt[:text])
      title = if hook.present?
                "#{target.series_name} (#{date_str}): #{hook}".slice(0, 100)
      else
                time_str = rec_time.strftime("%H:%M")
                "#{target.series_name} (#{date_str} #{time_str})".slice(0, 100)
      end

      # 4. Synthesize rich description
      desc_parts = [target.description_template.strip]
      snippet = stt[:text].to_s.strip.split("\n").first(4).join(" ")
      desc_parts << "\nSpoken Overview:\n\"#{snippet[0..300]}...\"" if snippet.present?
      desc_parts << "\nRecorded: #{date_human}"
      desc = desc_parts.join("\n\n").gsub(/[<>]/, "").strip.slice(0, 5000)

      # 5. Update YouTube video snippet
      payload = {
        "snippet" => {
          "title" => title,
          "description" => desc,
          "categoryId" => target.category_id || "28"
        }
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
        recorded_at: rec_time
      )

      # 8. Sync to canonical static site knowledge system
      SiteSyncService.sync_asset!(asset)
      Rails.logger.info("[RetroactiveEnrichmentService] Completed enrichment for #{asset.id}")
      asset
    end
  end
end
