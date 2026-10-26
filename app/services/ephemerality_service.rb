# frozen_string_literal: true

# EphemeralityService implements Digital Ephemerality with Sovereign Archiving
# (the "anchor_gravitational_tail" policy from the original intake pipeline).
#
# Policy:
# 1. When an asset uploads to an ephemerality-enabled series (e.g. ramblin-amblin),
#    its active privacy status is set to "public" so it appears on the channel immediately.
# 2. EphemeralityService inspects the active series playlist on YouTube.
# 3. It keeps the newest `carry_tail_count` (default: 2) videos as `public`.
# 4. Any videos rolling out of the active horizon (> `window_days`, default: 3 days,
#    or beyond the carry tail) are:
#    - Added to the series vault_playlist_id (PLYCKmHMYvC7s)
#    - Removed from the active playlist (PLNtb969T2-l0)
#    - Updated to retired_privacy ("private") on YouTube
#    - Updated to privacy: "private" in the local database
class EphemeralityService
  WINDOW_DAYS = 3
  CARRY_TAIL_COUNT = 2

  class << self
    def reconcile!(target, client: YoutubeClient.new)
      return unless target.ephemerality_enabled? && target.playlist_id.present? && target.vault_playlist_id.present?

      items = client.get_playlist_items(target.playlist_id)
      return if items.blank?

      # Sort newest published first
      sorted_items = items.sort_by do |it|
        published_str = it.dig("contentDetails", "videoPublishedAt") || it.dig("snippet", "publishedAt")
        published_str ? Time.parse(published_str).to_i : 0
      end.reverse

      cutoff_time = Time.now - (WINDOW_DAYS * 86_400)
      active_count = 0

      sorted_items.each do |it|
        item_id = it["id"]
        video_id = it.dig("contentDetails", "videoId") || it.dig("snippet", "resourceId", "videoId")
        next unless video_id

        published_str = it.dig("contentDetails", "videoPublishedAt") || it.dig("snippet", "publishedAt")
        published_at = published_str ? Time.parse(published_str) : Time.now

        # Keep the newest carry_tail_count within window active & public
        if active_count < CARRY_TAIL_COUNT && published_at >= cutoff_time
          active_count += 1
          begin
            client.set_video_privacy(video_id, "public")
            asset = MediaAsset.find_by(video_id: video_id)
            asset&.update(privacy: "public")
            Rails.logger.info("[EphemeralityService] Confirmed #{video_id} active and public (#{active_count}/#{CARRY_TAIL_COUNT})")
          rescue StandardError => e
            Rails.logger.warn("[EphemeralityService] Failed setting #{video_id} to public: #{e.message}")
          end
        else
          # Roll out to sovereign vault
          begin
            client.add_playlist_item(target.vault_playlist_id, video_id)
            client.delete_playlist_item(item_id)
            client.set_video_privacy(video_id, "private")
            asset = MediaAsset.find_by(video_id: video_id)
            asset&.update(privacy: "private")
            Rails.logger.info("[EphemeralityService] Retired #{video_id} to vault #{target.vault_playlist_id} as private")
          rescue StandardError => e
            Rails.logger.warn("[EphemeralityService] Failed retiring #{video_id}: #{e.message}")
          end
        end
      end
    end
  end
end
