# frozen_string_literal: true

require "fileutils"
require "tempfile"
require "yaml"

# Bridges published media assets back into just3ws.github.io's canonical knowledge system:
# 1. Writes structured transcript dossiers to _data/transcripts/<slug>.yml
# 2. Appends newly published videos to _data/video_assets.yml
class SiteSyncService
  SITE_ROOT = PipelineConfigService.site_root
  class SyncError < StandardError; end

  class << self
    def sync_asset!(asset)
      return false unless asset.video_id.present?

      raise SyncError, "Site root is unavailable: #{SITE_ROOT}" unless Dir.exist?(SITE_ROOT)

      with_sync_lock do
        video_assets_path = File.join(SITE_ROOT, "_data", "video_assets.yml")
        raw = load_video_manifest!(video_assets_path)

        target = asset.media_target
        items = raw.is_a?(Hash) ? raw["items"] : raw
        existing = items.find { |entry| (entry["platforms"] || []).any? { |platform| platform["asset_id"] == asset.video_id } }
        slug = existing&.fetch("transcript_id", nil).presence || existing&.fetch("id", nil).presence ||
               generate_slug(target.slug, asset.title)

        # 1. Save transcript dossier if transcript is present
        save_transcript_dossier(slug, asset, target) if asset.transcript_text.present?

        # 2. Register in _data/video_assets.yml
        register_in_video_assets(slug, asset, target, video_assets_path, raw)
      end
      true
    rescue SyncError
      raise
    rescue StandardError => e
      raise SyncError, "Site sync failed for asset ##{asset.id}: #{e.message}"
    end

    private

    def with_sync_lock
      lock_path = Rails.root.join("tmp/site_sync.lock")
      FileUtils.mkdir_p(lock_path.dirname)
      File.open(lock_path, File::RDWR | File::CREAT, 0o600) do |lock|
        lock.flock(File::LOCK_EX)
        yield
      ensure
        lock&.flock(File::LOCK_UN)
      end
    end

    def load_video_manifest!(path)
      raise SyncError, "Site video_assets.yml manifest is missing: #{path}" unless File.file?(path)

      raw = YAML.safe_load(File.read(path), permitted_classes: [Date, Time], aliases: true)
      valid_hash = raw.is_a?(Hash) && raw["items"].is_a?(Array)
      raise SyncError, "Site video_assets.yml manifest has an unsupported structure: #{path}" unless valid_hash || raw.is_a?(Array)

      raw
    rescue Psych::Exception, SystemCallError => e
      raise SyncError, "Site video_assets.yml manifest is invalid: #{e.message}"
    end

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
            "name" => target.test_only? ? "Synthetic voiceover" : "Mike Hall",
            "role" => target.test_only? ? "Synthetic narration for Panoramic View process verification" : "Host, #{target.series_name}"
          }
        },
        "turns" => turns
      }

      atomic_write(transcript_file, YAML.dump(payload))
      Rails.logger.info("[SiteSyncService] Saved transcript dossier to _data/transcripts/#{slug}.yml")
    end

    def register_in_video_assets(slug, asset, target, video_assets_path, raw)
      items = if raw.is_a?(Hash) && raw["items"].is_a?(Array)
                raw["items"]
      elsif raw.is_a?(Array)
                raw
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
          "speaker" => target.test_only? ? "Synthetic voiceover" : "Mike Hall",
          "role" => target.test_only? ? "Synthetic narration for Panoramic View process verification" : "Host, UGtastic",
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
      atomic_write(video_assets_path, YAML.dump(output_data))
    end

    def atomic_write(path, content)
      directory = File.dirname(path)
      FileUtils.mkdir_p(directory)
      Tempfile.create([".#{File.basename(path)}-", ".tmp"], directory) do |file|
        mode = File.exist?(path) ? File.stat(path).mode & 0o777 : 0o644
        file.chmod(mode)
        file.write(content)
        file.flush
        file.fsync
        File.rename(file.path, path)
      end
    end
  end
end
