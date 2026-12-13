# frozen_string_literal: true

# EphemeralityService implements Digital Ephemerality with Sovereign Archiving,
# Evergreen Pinning, and Playlist Deduplication (the "anchor_gravitational_tail" policy).
#
# Policy:
# 1. When an asset uploads to an ephemerality-enabled series (e.g. ramblin-amblin),
#    its active privacy status is set to "public" so it appears on the channel immediately.
# 2. EphemeralityService inspects the active series playlist on YouTube and removes any
#    duplicate playlistItem entries for the same video_id.
# 3. Any asset marked `evergreen: true` (or `pinned: true` in sidecar metadata) is
#    permanently exempt from rolling retirement: it remains `public` in the active
#    series playlist without consuming a `carry_tail_count` slot, and if missing
#    from the active playlist it is restored automatically.
# 4. For non-evergreen assets, it keeps the newest `carry_tail_count` (default: 5)
#    videos within `window_days` (default: 14 days) as `public`.
# 5. Any non-evergreen videos rolling out of the active horizon (> `window_days`
#    or beyond the carry tail) are:
#    - Added to the series vault_playlist_id (PLYCKmHMYvC7s)
#    - Removed from the active playlist (PLNtb969T2-l0)
#    - Updated to retired_privacy ("private") on YouTube
#    - Updated to privacy: "private" in the local database
class EphemeralityService
  WINDOW_DAYS = 14
  CARRY_TAIL_COUNT = 5

  class << self
    def reconcile!(target, client: YoutubeClient.new, now: Time.now)
      return unless target.ephemerality_enabled? && target.playlist_id.present? && target.vault_playlist_id.present?

      raw_items = Array(client.get_playlist_items(target.playlist_id))
      items = deduplicate_playlist_items!(raw_items, client: client)
      evergreen_vids = evergreen_video_ids_for(target)

      # Ensure any local evergreen assets with a video_id that are missing from the active playlist are restored
      present_vids = items.filter_map { |it| extract_video_id(it) }
      all_vids = (present_vids + evergreen_vids).uniq
      if all_vids.any? && client.respond_to?(:get_videos)
        begin
          client.get_videos(all_vids)
        rescue StandardError => e
          Rails.logger.warn("[EphemeralityService] Batch video pre-warm failed: #{e.message}")
        end
      end
      (evergreen_vids - present_vids).each do |missing_vid|
        begin
          client.add_playlist_item(target.playlist_id, missing_vid)
          client.set_video_privacy(missing_vid, "public")
          asset = MediaAsset.find_by(video_id: missing_vid)
          if asset
            asset.update(privacy: "public", evergreen: true, evergreen_requested: true,
              youtube_playlist_id: target.playlist_id)
            asset.record_event!("evergreen_restored", from_status: asset.status, to_status: asset.status,
              details: { "video_id" => missing_vid, "playlist_id" => target.playlist_id, "target_slug" => target.slug })
          end
          Rails.logger.info("[EphemeralityService] Restored evergreen video #{missing_vid} to active playlist #{target.playlist_id}")
        rescue StandardError => e
          Rails.logger.warn("[EphemeralityService] Failed restoring evergreen video #{missing_vid}: #{e.message}")
        end
      end

      return if items.blank?

      # Sort newest published first
      sorted_items = items.sort_by do |it|
        published_str = it.dig("contentDetails", "videoPublishedAt") || it.dig("snippet", "publishedAt")
        published_str ? Time.parse(published_str).to_i : 0
      end.reverse

      cutoff_time = now - (WINDOW_DAYS * 86_400)
      active_count = 0

      sorted_items.each do |it|
        item_id = it["id"]
        video_id = extract_video_id(it)
        next unless video_id

        asset = MediaAsset.find_by(video_id: video_id)
        is_evergreen = evergreen_vids.include?(video_id) || evergreen_asset?(asset)

        if is_evergreen
          begin
            client.set_video_privacy(video_id, "public")
            asset&.update(privacy: "public", evergreen: true, evergreen_requested: true)
            Rails.logger.info("[EphemeralityService] Preserved evergreen video #{video_id} active and public (exempt from horizon)")
          rescue StandardError => e
            Rails.logger.warn("[EphemeralityService] Failed confirming evergreen #{video_id} public: #{e.message}")
          end
          next
        end

        published_str = it.dig("contentDetails", "videoPublishedAt") || it.dig("snippet", "publishedAt")
        published_at = published_str ? Time.parse(published_str) : now

        # Keep the newest carry_tail_count within window active & public
        if active_count < CARRY_TAIL_COUNT && published_at >= cutoff_time
          active_count += 1
          begin
            client.set_video_privacy(video_id, "public")
            asset&.update(privacy: "public", evergreen: false, evergreen_requested: false)
            Rails.logger.info("[EphemeralityService] Confirmed #{video_id} active and public (#{active_count}/#{CARRY_TAIL_COUNT})")
          rescue StandardError => e
            Rails.logger.warn("[EphemeralityService] Failed setting #{video_id} to public: #{e.message}")
          end
        elsif asset && EvergreenCandidateScoringService.qualifies?(asset)
          begin
            client.set_video_privacy(video_id, "public")
            unless asset.evergreen_candidate? && asset.privacy == "public"
              asset.update(privacy: "public", evergreen_candidate: true)
              asset.record_event!(
                "ephemerality_retirement_deferred",
                from_status: asset.status,
                to_status: asset.status,
                details: { "video_id" => video_id, "target_slug" => target.slug, "reason" => "evergreen_candidate_breakout" }
              )
            end
            Rails.logger.info("[EphemeralityService] Deferred retirement for evergreen candidate #{video_id}")
          rescue StandardError => e
            Rails.logger.warn("[EphemeralityService] Failed deferring retirement for #{video_id}: #{e.message}")
          end
        else
          # Roll out to sovereign vault
          begin
            client.add_playlist_item(target.vault_playlist_id, video_id)
            client.delete_playlist_item(item_id)
            client.set_video_privacy(video_id, "private")
            if asset
              asset.update(privacy: "private", evergreen: false, evergreen_requested: false,
                youtube_playlist_id: target.vault_playlist_id)
              asset.record_event!("ephemerality_retired", from_status: asset.status, to_status: asset.status,
                details: {
                  "video_id" => video_id,
                  "from_playlist_id" => target.playlist_id,
                  "vault_playlist_id" => target.vault_playlist_id,
                  "target_slug" => target.slug
                })
            end
            Rails.logger.info("[EphemeralityService] Retired #{video_id} to vault #{target.vault_playlist_id} as private")
          rescue StandardError => e
            Rails.logger.warn("[EphemeralityService] Failed retiring #{video_id}: #{e.message}")
          end
        end
      end
    end

    def deduplicate_playlist_items!(items, client: YoutubeClient.new)
      seen_vids = {}
      unique_items = []

      items.each do |it|
        vid = extract_video_id(it)
        next unless vid

        if seen_vids[vid]
          begin
            client.delete_playlist_item(it["id"]) if it["id"].present?
            Rails.logger.info("[EphemeralityService] Removed duplicate playlist item #{it['id']} for video #{vid}")
          rescue StandardError => e
            Rails.logger.warn("[EphemeralityService] Failed deleting duplicate playlist item #{it['id']}: #{e.message}")
          end
        else
          seen_vids[vid] = true
          unique_items << it
        end
      end

      unique_items
    end

    def evergreen_asset?(asset)
      return false unless asset

      return asset.evergreen_requested? if asset.respond_to?(:evergreen_requested?)

      sidecar = asset.sidecar_data.is_a?(Hash) ? asset.sidecar_data : {}
      sidecar["evergreen"] == true || sidecar[:evergreen] == true ||
        sidecar["pinned"] == true || sidecar[:pinned] == true
    end

    private

    def extract_video_id(item)
      item.dig("contentDetails", "videoId") || item.dig("snippet", "resourceId", "videoId")
    end

    def evergreen_video_ids_for(target)
      db_vids = target.media_assets.where(evergreen_requested: true).where.not(video_id: [nil, ""]).pluck(:video_id)
      sidecar_vids = target.media_assets.where.not(video_id: [nil, ""]).select { |a| evergreen_asset?(a) }.map(&:video_id)
      (db_vids + sidecar_vids).compact.uniq
    end
  end
end
