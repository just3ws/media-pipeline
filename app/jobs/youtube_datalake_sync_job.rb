# frozen_string_literal: true

# YoutubeDatalakeSyncJob runs once daily right after the 02:00 CT YouTube API
# quota reset to capture all channel playlists, memberships, video privacy
# flags, statistics, and daily snapshots in ~25 API units.
class YoutubeDatalakeSyncJob < ApplicationJob
  queue_as :default

  def perform(min_reserve: YoutubeDatalakeSyncService::DEFAULT_MIN_QUOTA_RESERVE)
    result = YoutubeDatalakeSyncService.sync!(min_reserve: min_reserve)
    evergreen = if result[:status] == "synced"
      EvergreenCandidateScoringService.evaluate!(
        apply: true,
        sync_comments: YoutubeQuotaService.remaining_units > min_reserve,
        client: YoutubeClient.new,
        min_reserve: min_reserve
      )
    end
    planned = if result[:status] == "synced" && YoutubeQuotaService.remaining_units >= min_reserve
      YoutubePlannedPlaylistService.call(apply: true)
    end
    Rails.logger.info(
      "[YoutubeDatalakeSyncJob] status=#{result[:status]} " \
      "playlists=#{result[:playlists_synced]} videos=#{result[:videos_synced]} " \
      "snapshots=#{result[:snapshots_recorded]} evergreen_candidates_marked=#{evergreen ? evergreen[:candidates_marked] : 0} " \
      "planned_created=#{planned ? planned[:created].size : 0} " \
      "remaining=#{result[:remaining_units]}"
    )
    result.merge(planned_playlists: planned, evergreen_candidates: evergreen)
  end
end
