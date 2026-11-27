# frozen_string_literal: true

require "yaml"

class YoutubePlannedPlaylistService
  DEFAULT_CONFIG_PATH = Rails.root.join("config", "youtube_planned_playlists.yml")

  class << self
    def call(config_path: DEFAULT_CONFIG_PATH, apply: false, client: nil)
      entries = load_planned_playlists(config_path)
      existing_by_title = load_existing_by_title(apply: apply, client: client)

      created = []
      existing = []
      planned = []
      skipped_quota = []

      unit_cost = PipelineConfigService.quota_costs["playlist_insert"] || 50

      entries.each do |entry|
        title = entry.fetch("title").to_s.strip
        norm_title = normalize_title(title)
        if existing_by_title.key?(norm_title)
          existing << entry.merge("playlist_id" => existing_by_title[norm_title], "status" => "exists")
          next
        end

        unless apply
          planned << entry.merge("status" => "would_create", "estimated_units" => unit_cost)
          next
        end

        if YoutubeQuotaService.in_cooldown? || YoutubeQuotaService.remaining_units < unit_cost
          skipped_quota << entry.merge("status" => "skipped_quota", "estimated_units" => unit_cost)
          next
        end

        yt_client = client || YoutubeClient.new
        resp = begin
          yt_client.create_public_playlist(title: title, description: entry.fetch("description").to_s.strip)
        rescue YoutubeClient::QuotaExceededError
          skipped_quota << entry.merge("status" => "skipped_quota", "estimated_units" => unit_cost)
          next
        end
        pl_id = resp["id"]

        if pl_id.present?
          YoutubePlaylist.find_or_initialize_by(playlist_id: pl_id).update!(
            title: title,
            description: entry.fetch("description").to_s.strip,
            privacy_status: entry["privacy_status"].presence || "public",
            item_count: 0,
            video_ids: [],
            synced_at: Time.current
          )
        end

        existing_by_title[norm_title] = pl_id
        created << entry.merge("playlist_id" => pl_id, "status" => "created", "units_spent" => unit_cost)
      end

      {
        apply: apply,
        config_path: config_path.to_s,
        unit_cost_each: unit_cost,
        estimated_total_units: planned.size * unit_cost,
        created: created,
        existing: existing,
        planned: planned,
        skipped_quota: skipped_quota
      }
    end

    private

    def load_planned_playlists(path)
      return [] unless File.file?(path)

      parsed = YAML.safe_load_file(path, permitted_classes: [], aliases: false) || {}
      Array(parsed["planned_playlists"])
    end

    def load_existing_by_title(apply:, client:)
      map = {}
      YoutubePlaylist.where.not(title: [nil, ""]).find_each do |pl|
        map[normalize_title(pl.title)] = pl.playlist_id
      end

      if apply && !YoutubeQuotaService.in_cooldown? && YoutubeQuotaService.remaining_units >= 1
        yt_client = client || YoutubeClient.new
        Array(yt_client.get_playlists).each do |pl|
          t = pl.dig("snippet", "title").to_s
          map[normalize_title(t)] = pl["id"] if t.present? && pl["id"].present?
        end
      end

      map
    end

    def normalize_title(str)
      str.to_s.downcase.gsub(/\s+/, " ").strip
    end
  end
end
