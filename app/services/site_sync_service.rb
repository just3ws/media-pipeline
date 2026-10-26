# frozen_string_literal: true

require "fileutils"
require "yaml"

# Bridges published media assets back into just3ws.github.io's canonical knowledge system:
# 1. Writes structured transcript dossiers to _data/transcripts/<slug>.yml
# 2. Appends newly published videos to _data/video_assets.yml
class SiteSyncService
  SITE_ROOT = PipelineConfigService.site_root

  class << self
    def sync_asset!(asset)
      return unless Dir.exist?(SITE_ROOT) && asset.video_id.present?

      target = asset.media_target
      slug = generate_slug(target.slug, asset.title)

      # 1. Save transcript dossier if transcript is present
      save_transcript_dossier(slug, asset, target) if asset.transcript_text.present?

      # 2. Register in _data/video_assets.yml
      register_in_video_assets(slug, asset, target)
    end

    private

    def generate_slug(target_slug, title)
      clean = title.to_s.downcase.gsub(/[^a-z0-9\s-]/, "").gsub(/\s+/, "-").strip
      clean = clean.slice(0, 60).sub(/-+\z/, "")
      clean.start_with?(target_slug) ? clean : "#{target_slug}-#{clean}"
    end

    def save_transcript_dossier(slug, asset, target)
      transcripts_dir = File.join(SITE_ROOT, "_data", "transcripts")
      FileUtils.mkdir_p(transcripts_dir)
      transcript_file = File.join(transcripts_dir, "#{slug}.yml")

      turns = []
      text_blocks = asset.transcript_text.split(/(?<=[.?!])\s+/).each_slice(4).map { |s| s.join(" ") }
      text_blocks.each do |block|
        next if block.strip.empty?

        clean_block = block.strip.gsub("\u2014", ": ").gsub(/\s+--\s+/, ": ")
        turns << {
          "speaker" => "M1",
          "text" => clean_block
        }
      end

      payload = {
        "speaker_map" => {
          "M1" => {
            "name" => "Mike Hall",
            "role" => "Host, #{target.series_name}"
          }
        },
        "turns" => turns
      }

      File.write(transcript_file, YAML.dump(payload))
      Rails.logger.info("[SiteSyncService] Saved transcript dossier to _data/transcripts/#{slug}.yml")
    end

    def register_in_video_assets(slug, asset, target)
      video_assets_path = File.join(SITE_ROOT, "_data", "video_assets.yml")
      return unless File.exist?(video_assets_path)

      raw = YAML.safe_load(File.read(video_assets_path), permitted_classes: [Date, Time], aliases: true) rescue nil
      items = if raw.is_a?(Hash) && raw["items"].is_a?(Array)
                raw["items"]
      elsif raw.is_a?(Array)
                raw
      else
                []
      end

      clean_title = asset.title.to_s.gsub("\u2014", ": ")
      clean_desc = asset.description.to_s.gsub("\u2014", ": ")
      clean_tags = Array(asset.tags).map { |t| t.to_s.gsub("\u2014", ": ") }

      existing = items.find { |a| a["id"] == slug || (a["platforms"] || []).any? { |p| p["asset_id"] == asset.video_id } }

      if existing
        existing["title"] = clean_title
        existing["description"] = clean_desc
        existing["tags"] = clean_tags
        if asset.respond_to?(:evergreen?) && asset.evergreen?
          existing["evergreen"] = true
        else
          existing.delete("evergreen")
        end
        (existing["platforms"] || []).each do |p|
          if p["platform"] == "youtube" && p["asset_id"] == asset.video_id
            p["title_on_platform"] = clean_title
          end
        end
        Rails.logger.info("[SiteSyncService] Updated existing asset in _data/video_assets.yml: #{slug}")
      else
        asset_entry = {
          "id" => slug,
          "source_filename" => asset.filename,
          "title" => clean_title,
          "speaker" => "Mike Hall",
          "role" => "Host, UGtastic",
          "transcript_id" => slug,
          "description" => clean_desc,
          "platforms" => [
            {
              "platform" => "youtube",
              "asset_id" => asset.video_id,
              "url" => "https://youtu.be/#{asset.video_id}",
              "embed_url" => "https://www.youtube.com/embed/#{asset.video_id}",
              "title_on_platform" => clean_title,
              "published_date" => (asset.recorded_at || Time.now).strftime("%Y-%m-%d")
            }
          ],
          "primary_platform" => "youtube",
          "published_date" => (asset.recorded_at || Time.now).strftime("%Y-%m-%d"),
          "tags" => clean_tags,
          "chapters" => [
            { "time" => "00:00", "title" => "Introduction & Context" }
          ]
        }
        asset_entry["evergreen"] = true if asset.respond_to?(:evergreen?) && asset.evergreen?
        items << asset_entry
        Rails.logger.info("[SiteSyncService] Registered new asset in _data/video_assets.yml: #{slug}")
      end

      output_data = raw.is_a?(Hash) ? raw.merge("items" => items) : items
      File.write(video_assets_path, YAML.dump(output_data))
    end
  end
end
