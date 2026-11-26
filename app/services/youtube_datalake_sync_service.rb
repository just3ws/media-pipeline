# frozen_string_literal: true

require "digest"
require "time"

class YoutubeDatalakeSyncService
  DEFAULT_MIN_QUOTA_RESERVE = 100
  YOUTUBE_ID_PATTERN = /\A[A-Za-z0-9_-]{11}\z/

  class << self
    def sync!(client: YoutubeClient.new, include_playlists: true, include_videos: true, min_reserve: DEFAULT_MIN_QUOTA_RESERVE, force: false)
      if !force && (YoutubeQuotaService.in_cooldown? || YoutubeQuotaService.remaining_units < min_reserve.to_i)
        return {
          status: "skipped_quota",
          remaining_units: YoutubeQuotaService.remaining_units,
          min_reserve: min_reserve.to_i,
          in_cooldown: YoutubeQuotaService.in_cooldown?,
          playlists_synced: 0,
          videos_synced: 0,
          snapshots_recorded: 0
        }
      end

      now = Time.current
      today = now.to_date
      playlist_membership = Hash.new { |h, k| h[k] = [] }
      playlists_synced = 0
      discovered_video_ids = []

      if include_playlists
        playlists_synced, discovered_video_ids = sync_playlists!(client, playlist_membership: playlist_membership, now: now)
      end

      videos_synced = 0
      snapshots_recorded = 0
      missing_marked = 0

      if include_videos
        catalog_ids = MediaAsset.where.not(video_id: [nil, ""]).pluck(:video_id)
        existing_ids = YoutubeVideo.pluck(:video_id)
        all_ids = (catalog_ids + discovered_video_ids + existing_ids).compact.uniq.select { |id| id.match?(YOUTUBE_ID_PATTERN) }

        assets_by_video_id = MediaAsset.where(video_id: all_ids).index_by(&:video_id)
        remote_items = all_ids.any? ? Array(client.get_videos(all_ids, force_refresh: true)) : []
        found_ids = {}

        remote_items.each do |payload|
          vid = payload["id"]
          next if vid.blank?

          found_ids[vid] = true
          record = upsert_video_payload!(
            payload,
            media_asset: assets_by_video_id[vid],
            playlist_ids: playlist_membership[vid].presence,
            synced_at: now,
            record_snapshot: true,
            captured_on: today
          )
          if record
            videos_synced += 1
            snapshots_recorded += 1
          end
        end

        missing_ids = all_ids.reject { |vid| found_ids[vid] }
        if missing_ids.any?
          missing_marked = YoutubeVideo.where(video_id: missing_ids, missing_on_youtube_at: nil)
                                       .update_all(missing_on_youtube_at: now, synced_at: now, updated_at: now)
        end
      end

      {
        status: "synced",
        synced_at: now.iso8601,
        playlists_synced: playlists_synced,
        videos_synced: videos_synced,
        snapshots_recorded: snapshots_recorded,
        missing_marked: missing_marked,
        remaining_units: YoutubeQuotaService.remaining_units
      }
    end

    def seed_from_catalog!
      now = Time.current
      seeded = 0
      MediaAsset.where.not(video_id: [nil, ""]).find_each do |asset|
        next unless asset.video_id.to_s.match?(YOUTUBE_ID_PATTERN)

        record = YoutubeVideo.find_or_initialize_by(video_id: asset.video_id)
        next if record.persisted? && record.synced_at.present?

        record.assign_attributes(
          media_asset_id: asset.id,
          title: record.title.presence || asset.title,
          description: record.description.presence || asset.description,
          tags: record.tags.presence || Array(asset.tags),
          privacy_status: record.privacy_status.presence || asset.privacy,
          duration_seconds: record.duration_seconds || asset.duration_seconds&.to_i,
          published_at: record.published_at || asset.published_at,
          playlist_ids: record.playlist_ids.presence || Array(asset.youtube_playlist_id).compact
        )
        record.save!
        seeded += 1
      end
      { seeded: seeded, total_youtube_videos: YoutubeVideo.count, seeded_at: now.iso8601 }
    end

    def upsert_video_payload!(payload, media_asset: nil, playlist_ids: nil, synced_at: Time.current, record_snapshot: true, captured_on: Date.current)
      return nil unless payload.is_a?(Hash) && payload["id"].present?

      vid = payload["id"].to_s
      snippet = payload["snippet"] || {}
      status = payload["status"] || {}
      stats = payload["statistics"] || {}
      content = payload["contentDetails"] || {}

      record = YoutubeVideo.find_or_initialize_by(video_id: vid)
      asset_id = media_asset&.id || record.media_asset_id || MediaAsset.where(video_id: vid).pick(:id)
      merged_playlists = playlist_ids ? Array(playlist_ids).compact.uniq : record.playlist_ids

      attrs = {
        media_asset_id: asset_id,
        etag: payload["etag"].presence || record.etag,
        raw_payload: record.raw_payload.to_h.deep_merge(payload),
        playlist_ids: merged_playlists,
        synced_at: synced_at,
        missing_on_youtube_at: nil
      }

      if snippet.any?
        attrs[:channel_id] = snippet["channelId"] if snippet.key?("channelId")
        attrs[:title] = snippet["title"] if snippet.key?("title")
        attrs[:description] = snippet["description"] if snippet.key?("description")
        attrs[:tags] = Array(snippet["tags"]) if snippet.key?("tags")
        attrs[:category_id] = snippet["categoryId"] if snippet.key?("categoryId")
        attrs[:default_language] = snippet["defaultLanguage"] if snippet.key?("defaultLanguage")
        attrs[:default_audio_language] = snippet["defaultAudioLanguage"] if snippet.key?("defaultAudioLanguage")
        if snippet["publishedAt"].present?
          attrs[:published_at] = (Time.iso8601(snippet["publishedAt"]) rescue record.published_at)
        end
      end

      if status.any?
        attrs[:privacy_status] = status["privacyStatus"] if status.key?("privacyStatus")
        attrs[:upload_status] = status["uploadStatus"] if status.key?("uploadStatus")
      end

      if content["duration"].present?
        attrs[:duration_seconds] = parse_iso8601_duration(content["duration"])
      end

      if stats.any?
        attrs[:view_count] = stats["viewCount"].to_i if stats.key?("viewCount")
        attrs[:like_count] = stats["likeCount"].to_i if stats.key?("likeCount")
        attrs[:comment_count] = stats["commentCount"].to_i if stats.key?("commentCount")
      end

      record.assign_attributes(attrs)
      record.save!

      record_daily_snapshot!(record, captured_on: captured_on) if record_snapshot
      record
    rescue ActiveRecord::StatementInvalid
      # Table may not exist yet during early boot/migrations; never fail caller writes.
      nil
    end

    def record_playlist_membership!(playlist_id, video_id, action: :add, synced_at: Time.current)
      return if playlist_id.blank? || video_id.blank?

      playlist = YoutubePlaylist.find_or_initialize_by(playlist_id: playlist_id.to_s)
      playlist.media_target_id ||= MediaTarget.where(playlist_id: playlist_id.to_s).or(MediaTarget.where(vault_playlist_id: playlist_id.to_s)).pick(:id)
      vids = Array(playlist.video_ids).map(&:to_s)
      if action == :add
        vids << video_id.to_s unless vids.include?(video_id.to_s)
      elsif action == :remove
        vids.delete(video_id.to_s)
      end
      playlist.update!(video_ids: vids, item_count: vids.size, synced_at: synced_at)

      yt_video = YoutubeVideo.find_by(video_id: video_id.to_s)
      if yt_video
        pl_ids = Array(yt_video.playlist_ids).map(&:to_s)
        if action == :add
          pl_ids << playlist_id.to_s unless pl_ids.include?(playlist_id.to_s)
        elsif action == :remove
          pl_ids.delete(playlist_id.to_s)
        end
        yt_video.update!(playlist_ids: pl_ids, synced_at: synced_at)
      end
    rescue ActiveRecord::StatementInvalid
      nil
    end

    def parse_iso8601_duration(iso_str)
      match = iso_str.to_s.match(/\APT(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?\z/i)
      return nil unless match

      (match[1].to_i * 3600) + (match[2].to_i * 60) + match[3].to_i
    end

    private

    def sync_playlists!(client, playlist_membership:, now:)
      targets_by_playlist = {}
      MediaTarget.find_each do |t|
        targets_by_playlist[t.playlist_id] = t.id if t.playlist_id.present?
        targets_by_playlist[t.vault_playlist_id] = t.id if t.vault_playlist_id.present?
      end

      remote_playlists = client.respond_to?(:get_playlists) ? Array(client.get_playlists) : []
      remote_by_id = remote_playlists.index_by { |p| p["id"] }
      playlist_ids = (targets_by_playlist.keys + remote_by_id.keys).compact.uniq

      discovered_vids = []
      synced = 0

      playlist_ids.each do |pl_id|
        meta = remote_by_id[pl_id] || {}
        items = Array(client.get_playlist_items(pl_id, force_refresh: true))
        vids = items.filter_map { |it| it.dig("contentDetails", "videoId") || it.dig("snippet", "resourceId", "videoId") }.uniq

        vids.each do |vid|
          playlist_membership[vid] << pl_id unless playlist_membership[vid].include?(pl_id)
          discovered_vids << vid
        end

        record = YoutubePlaylist.find_or_initialize_by(playlist_id: pl_id)
        record.assign_attributes(
          media_target_id: targets_by_playlist[pl_id] || record.media_target_id,
          title: meta.dig("snippet", "title").presence || record.title,
          description: meta.dig("snippet", "description").presence || record.description,
          privacy_status: meta.dig("status", "privacyStatus").presence || record.privacy_status,
          item_count: vids.size,
          video_ids: vids,
          etag: meta["etag"].presence || record.etag,
          synced_at: now
        )
        record.save!
        synced += 1
      rescue StandardError => e
        Rails.logger.warn("[YoutubeDatalakeSyncService] Failed syncing playlist #{pl_id}: #{e.message}")
      end

      [synced, discovered_vids.uniq]
    end

    def record_daily_snapshot!(record, captured_on:)
      snapshot = YoutubeVideoSnapshot.find_or_initialize_by(
        youtube_video_id: record.id,
        captured_on: captured_on
      )
      snapshot.assign_attributes(
        privacy_status: record.privacy_status,
        view_count: record.view_count,
        like_count: record.like_count,
        comment_count: record.comment_count,
        title_sha256: record.title.present? ? Digest::SHA256.hexdigest(record.title) : nil,
        description_sha256: record.description.present? ? Digest::SHA256.hexdigest(record.description) : nil,
        playlist_ids: Array(record.playlist_ids)
      )
      snapshot.save!
    end
  end
end
