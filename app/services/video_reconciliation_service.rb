# frozen_string_literal: true

require "time"

class VideoReconciliationService
  YOUTUBE_ID_PATTERN = /\A[A-Za-z0-9_-]{11}\z/

  def call(include_youtube: false, client: nil)
    assets = MediaAsset.includes(:media_target).where.not(video_id: [nil, ""]).to_a
    report = {
      local: local_report(assets),
      youtube: nil
    }
    report[:youtube] = youtube_report(assets, client || YoutubeClient.new) if include_youtube
    report
  end

  private

  def local_report(assets)
    duplicate_video_ids = assets.group_by(&:video_id).filter_map do |video_id, matching_assets|
      next if matching_assets.size < 2

      { video_id: video_id, asset_ids: matching_assets.map(&:id) }
    end

    title_collisions = assets.reject { |asset| asset.title.blank? }
                             .group_by { |asset| asset.title.downcase.gsub(/\s+/, " ").strip }
                             .filter_map do |normalized_title, matching_assets|
      next if matching_assets.map(&:video_id).uniq.size < 2

      {
        normalized_title: normalized_title,
        assets: matching_assets.map { |asset| { id: asset.id, video_id: asset.video_id, title: asset.title } }
      }
    end

    legacy_ids = assets.select { |asset| asset.video_id !~ YOUTUBE_ID_PATTERN }

    {
      asset_count: MediaAsset.count,
      linked_asset_count: assets.size,
      duplicate_video_ids: duplicate_video_ids,
      title_collision_candidates: title_collisions,
      non_youtube_id_records: legacy_ids.map { |asset| { id: asset.id, video_id: asset.video_id, filename: asset.filename } }
    }
  end

  def load_youtube_videos(video_ids, client)
    videos = {}
    errors = {}

    if client.respond_to?(:get_videos)
      video_ids.each_slice(50) do |batch|
        Array(client.get_videos(batch)).each { |video| videos[video["id"]] = video }
      rescue StandardError => e
        batch.each { |video_id| errors[video_id] = e.message }
      end
    else
      video_ids.each do |video_id|
        videos[video_id] = client.get_video(video_id)
      rescue StandardError => e
        errors[video_id] = e.message
      end
    end

    [videos, errors]
  end

  def youtube_report(assets, client)
    remote = {
      checked: 0,
      found: 0,
      missing: [],
      errors: [],
      metadata_drift: [],
      likely_duplicate_upload_candidates: [],
      playlist_checks: []
    }
    remote_videos = []

    video_ids = assets.map(&:video_id).uniq.select { |video_id| video_id.match?(YOUTUBE_ID_PATTERN) }.sort
    remote[:checked] = video_ids.size
    videos_by_id, errors_by_id = load_youtube_videos(video_ids, client)
    remote[:errors].concat(errors_by_id.map { |video_id, message| { video_id: video_id, message: message } })

    video_ids.each do |video_id|
      matching_assets = assets.select { |asset| asset.video_id == video_id }
      next if errors_by_id.key?(video_id)

      video = videos_by_id[video_id]
      unless video
        remote[:missing] << { video_id: video_id, asset_ids: matching_assets.map(&:id) }
        next
      end

      remote[:found] += 1
      snippet = video["snippet"] || {}
      status = video["status"] || {}
      remote_videos << {
        video_id: video_id,
        title: snippet["title"],
        duration: video.dig("contentDetails", "duration"),
        published_at: snippet["publishedAt"],
        privacy: status["privacyStatus"],
        views: video.dig("statistics", "viewCount").to_s.to_i,
        asset_ids: matching_assets.map(&:id)
      }
      matching_assets.each do |asset|
        diffs = []
        diffs << "title" if asset.title.present? && asset.title != snippet["title"]
        diffs << "description" if asset.description.present? && asset.description != snippet["description"]
        diffs << "privacy" if asset.privacy.present? && asset.privacy != status["privacyStatus"]
        next if diffs.empty?

        remote[:metadata_drift] << {
          asset_id: asset.id,
          video_id: video_id,
          fields: diffs,
          local_title: asset.title,
          youtube_title: snippet["title"]
        }
      end
    end

    remote[:likely_duplicate_upload_candidates] = likely_duplicate_upload_candidates(remote_videos)

    configured_playlists.each do |target, role, playlist_id|
      target_assets = assets.select { |asset| asset.media_target_id == target.id }
      expected_ids = target_assets.select do |asset|
        assigned_playlist_id(asset) == playlist_id &&
          !(role == :active && target.ephemerality_enabled && asset.privacy == "private")
      end.map(&:video_id).uniq
      begin
        items = Array(client.get_playlist_items(playlist_id))
        video_ids = items.map { |item| item.dig("contentDetails", "videoId") || item.dig("snippet", "resourceId", "videoId") }.compact
        local_by_video_id = assets.index_by(&:video_id)
        duplicate_references = items.group_by do |item|
          item.dig("contentDetails", "videoId") || item.dig("snippet", "resourceId", "videoId")
        end.filter_map do |video_id, matches|
          next if video_id.blank? || matches.map { |item| item["id"] }.compact.uniq.size < 2

          { video_id: video_id, playlist_item_ids: matches.map { |item| item["id"] }.compact.uniq }
        end

        remote[:playlist_checks] << {
          target: target.slug,
          role: role,
          playlist_id: playlist_id,
          remote_item_count: items.size,
          duplicate_references: duplicate_references,
          locally_assigned_missing_remotely: expected_ids - video_ids,
          local_assets_with_other_primary_playlist: video_ids.uniq.filter_map do |video_id|
            asset = local_by_video_id[video_id]
            next unless asset && assigned_playlist_id(asset) != playlist_id

            {
              video_id: video_id,
              asset_id: asset.id,
              target: asset.media_target&.slug,
              assigned_playlist_id: assigned_playlist_id(asset)
            }
          end,
          remotely_unlinked_locally: video_ids.uniq - local_by_video_id.keys
        }
      rescue StandardError => e
        remote[:errors] << { playlist_id: playlist_id, message: e.message }
      end
    end

    remote
  end

  def configured_playlists
    MediaTarget.order(:slug).flat_map do |target|
      [[:active, target.playlist_id], [:vault, target.vault_playlist_id]].filter_map do |role, playlist_id|
        [target, role, playlist_id] if playlist_id.present?
      end
    end
  end

  def assigned_playlist_id(asset)
    asset.youtube_playlist_id.presence || asset.media_target&.playlist_id
  end

  def likely_duplicate_upload_candidates(videos)
    videos.group_by do |video|
      [video[:title].to_s.downcase.gsub(/\s+/, " ").strip, video[:duration]]
    end.flat_map do |_key, matching_videos|
      ordered = matching_videos.filter_map do |video|
        published_at = Time.iso8601(video[:published_at]) if video[:published_at].present?
        [published_at, video] if published_at
      end.sort_by(&:first)

      clusters = []
      ordered.each do |entry|
        if clusters.last && entry.first - clusters.last.last.first <= 300
          clusters.last << entry
        else
          clusters << [entry]
        end
      end

      clusters.filter_map do |cluster|
        next if cluster.size < 2

        {
          title: cluster.first.last[:title],
          duration: cluster.first.last[:duration],
          uploads: cluster.map { |_time, video| video }
        }
      end
    end
  end
end
