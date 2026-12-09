# frozen_string_literal: true

require "yaml"

# Imports refreshed video metadata (title, description, recorded_at, playlist_ids)
# from just3ws.github.io/_data/video_assets.yml into MediaAsset and optionally
# pushes diffs to YouTube in quota-bounded, impact-prioritized batches.
class SiteVideoAssetsImportService
  YOUTUBE_ID_REGEX = %r{(?:v=|youtu\.be/|embed/|shorts/)([A-Za-z0-9_-]{11})}
  UPDATE_COST = 50
  PLAYLIST_INSERT_COST = 50

  def initialize(
    video_assets_path: PipelineConfigService.video_assets_path,
    client: YoutubeClient.new,
    min_quota_reserve: PipelineConfigService.drift_min_quota_reserve
  )
    @video_assets_path = video_assets_path
    @client = client
    @min_quota_reserve = min_quota_reserve.to_i
  end

  def call(dry_run: true, push_youtube: false, include_recording_details: false, batch_limit: nil)
    stats = initial_stats
    candidates = collect_candidates(stats: stats)
    prioritized = prioritize_by_impact(candidates)

    prioritized.each do |item|
      sync_db_asset(item[:asset], item[:desired], stats: stats) if item[:asset] && !dry_run

      metadata_diff = metadata_update_needed?(item[:yv], item[:desired], include_recording_details: include_recording_details)
      missing_playlists = item[:desired][:playlist_ids] - Array(item[:yv]&.playlist_ids)
      next unless metadata_diff || missing_playlists.any?

      stats[:pending_videos] += 1
      stats[:estimated_units] += (metadata_diff ? UPDATE_COST : 0) + (missing_playlists.size * PLAYLIST_INSERT_COST)
      next if dry_run || !push_youtube
      next if stats[:quota_stopped] || (batch_limit && stats[:youtube_updated] >= batch_limit)

      push_to_youtube(
        video_id: item[:video_id],
        asset: item[:asset],
        yv: item[:yv],
        desired: item[:desired],
        metadata_diff: metadata_diff,
        missing_playlists: missing_playlists,
        stats: stats
      )
    end

    stats[:remaining_videos] = [stats[:pending_videos] - stats[:youtube_updated], 0].max
    stats[:top_pending] = prioritized
                          .select { |item| metadata_update_needed?(item[:yv], item[:desired], include_recording_details: include_recording_details) || (item[:desired][:playlist_ids] - Array(item[:yv]&.playlist_ids)).any? }
                          .first(10)
                          .map { |item| { video_id: item[:video_id], view_count: item[:yv]&.view_count.to_i, title: item[:desired][:title] } }
    stats
  end

  private

  def load_entries
    raise ArgumentError, "Missing video_assets.yml: #{@video_assets_path}" unless File.file?(@video_assets_path)

    raw = YAML.safe_load(File.read(@video_assets_path), permitted_classes: [Date, Time])
    raw.is_a?(Hash) ? (raw["assets"] || raw.values).flatten : Array(raw)
  end

  def canonical_channel_id
    YoutubeVideo.where.not(media_asset_id: nil)
                .where.not(channel_id: [nil, ""])
                .group(:channel_id)
                .count
                .max_by { |_, count| count }
                &.first
  end

  def initial_stats
    {
      scanned: 0,
      skipped_external: 0,
      unmatched: 0,
      matched_assets: 0,
      matched_youtube_only: 0,
      db_updated: 0,
      youtube_updated: 0,
      playlists_added: 0,
      pending_videos: 0,
      remaining_videos: 0,
      estimated_units: 0,
      quota_stopped: false,
      errors: []
    }
  end

  def collect_candidates(stats:)
    entries = load_entries
    canonical_channel = canonical_channel_id
    candidates = []

    entries.each do |entry|
      next unless entry.is_a?(Hash)

      Array(entry["platforms"]).each do |plat|
        next unless plat.is_a?(Hash) && plat["platform"] == "youtube"

        item = build_candidate(entry, plat, canonical_channel: canonical_channel, stats: stats)
        candidates << item if item
      end
    end

    candidates
  end

  def build_candidate(entry, plat, canonical_channel:, stats:)
    video_id = extract_video_id(plat)
    return nil if video_id.blank?

    stats[:scanned] += 1
    yv = YoutubeVideo.find_by(video_id: video_id)
    if yv&.channel_id.present? && canonical_channel.present? && yv.channel_id != canonical_channel
      stats[:skipped_external] += 1
      return nil
    end

    asset = MediaAsset.find_by(video_id: video_id) || yv&.media_asset
    if asset
      stats[:matched_assets] += 1
    elsif yv
      stats[:matched_youtube_only] += 1
    else
      stats[:unmatched] += 1
      return nil
    end

    {
      video_id: video_id,
      yv: yv,
      asset: asset,
      desired: build_desired_metadata(entry, plat)
    }
  end

  def prioritize_by_impact(candidates)
    candidates.sort_by do |item|
      yv = item[:yv]
      [
        -(yv&.view_count.to_i),
        -(yv&.like_count.to_i),
        -(yv&.published_at&.to_i || 0),
        item[:video_id]
      ]
    end
  end

  def extract_video_id(plat)
    url = plat["url"].to_s.presence || plat["embed_url"].to_s
    match = url.match(YOUTUBE_ID_REGEX)
    match ? match[1] : nil
  end

  def build_desired_metadata(entry, plat)
    recorded_at = parse_recorded_at(entry["recorded_at"])
    playlist_ids = ([plat["playlist_id"]] + Array(plat["playlist_ids"])).compact.reject(&:blank?).uniq
    {
      title: plat["title_on_platform"].presence || entry["title"].presence,
      description: plat["description"].presence || entry["description"].presence,
      recorded_at: recorded_at,
      playlist_ids: playlist_ids
    }
  end

  def parse_recorded_at(value)
    return nil if value.blank?
    return Time.utc(value.year, value.month, value.day) if value.is_a?(Date) && !value.is_a?(Time)

    if value.is_a?(String)
      str = value.strip
      if str.match?(/\A\d{4}-\d{2}-\d{2}\z/)
        d = Date.iso8601(str)
        return Time.utc(d.year, d.month, d.day)
      end
      return Time.zone.parse(str)
    end

    return value.to_time if value.respond_to?(:to_time)

    Time.zone.parse(value.to_s)
  rescue ArgumentError
    nil
  end

  def sync_db_asset(asset, desired, stats:)
    attrs = {}
    attrs[:title] = desired[:title] if desired[:title].present? && desired[:title] != asset.title
    attrs[:description] = desired[:description] if desired[:description].present? && desired[:description] != asset.description
    if desired[:recorded_at].present? && asset.recorded_at&.to_date != desired[:recorded_at].to_date
      attrs[:recorded_at] = desired[:recorded_at]
    end
    primary_playlist = desired[:playlist_ids].first
    if primary_playlist.present? && asset.youtube_playlist_id.blank?
      attrs[:youtube_playlist_id] = primary_playlist
    end
    return if attrs.empty?

    asset.update!(attrs)
    stats[:db_updated] += 1
  end

  def metadata_update_needed?(yv, desired, include_recording_details:)
    return true unless yv
    return true if desired[:title].present? && desired[:title] != yv.title
    return true if desired[:description].present? && desired[:description] != yv.description.to_s

    if include_recording_details && desired[:recorded_at].present?
      remote_date = yv.raw_payload.to_h.dig("recordingDetails", "recordingDate").to_s[0, 10]
      desired_date = desired[:recorded_at].utc.strftime("%Y-%m-%d")
      return true if remote_date != desired_date
    end

    false
  end

  def push_to_youtube(video_id:, asset:, yv:, desired:, metadata_diff:, missing_playlists:, stats:)
    needed_units = (metadata_diff ? UPDATE_COST : 0) + (missing_playlists.size * PLAYLIST_INSERT_COST)
    if YoutubeQuotaService.remaining_units.to_i < @min_quota_reserve + needed_units
      stats[:quota_stopped] = true
      return
    end

    if metadata_diff
      perform_video_update(video_id, asset, yv, desired)
      stats[:youtube_updated] += 1
    end

    missing_playlists.each do |playlist_id|
      if YoutubeQuotaService.remaining_units.to_i < @min_quota_reserve + PLAYLIST_INSERT_COST
        stats[:quota_stopped] = true
        break
      end
      @client.add_playlist_item(playlist_id, video_id)
      stats[:playlists_added] += 1
      yv&.update!(playlist_ids: (Array(yv.playlist_ids) + [playlist_id]).uniq)
    end
  rescue StandardError => e
    stats[:errors] << { video_id: video_id, error: e.message }
  end

  def perform_video_update(video_id, asset, yv, desired)
    if asset
      asset.sync_to_youtube!(client: @client)
    else
      snippet = {
        "title" => desired[:title].presence || yv.title,
        "description" => desired[:description].presence || yv.description.to_s,
        "categoryId" => yv.raw_payload.to_h.dig("snippet", "categoryId").presence || "28"
      }
      tags = yv.raw_payload.to_h.dig("snippet", "tags")
      snippet["tags"] = tags if tags.present?
      payload = { "snippet" => snippet }
      if desired[:recorded_at].present?
        payload["recordingDetails"] = { "recordingDate" => desired[:recorded_at].utc.strftime("%Y-%m-%dT%H:%M:%SZ") }
      end
      @client.update_video(video_id, payload)
    end

    return unless yv

    updated_raw = yv.raw_payload.to_h.deep_dup
    if desired[:recorded_at].present?
      updated_raw["recordingDetails"] = { "recordingDate" => desired[:recorded_at].utc.strftime("%Y-%m-%dT%H:%M:%SZ") }
    end
    yv.update!(
      title: desired[:title].presence || yv.title,
      description: desired[:description].presence || yv.description.to_s,
      raw_payload: updated_raw
    )
  end
end
