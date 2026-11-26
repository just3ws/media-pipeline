# frozen_string_literal: true

# YoutubeDatalakeSyncJob runs once daily right after the 02:00 CT YouTube API
# quota reset to capture all channel playlists, memberships, video privacy
# flags, statistics, and daily snapshots in ~25 API units.
class YoutubeDatalakeSyncJob < ApplicationJob
  queue_as :default

  def perform(min_reserve: YoutubeDatalakeSyncService::DEFAULT_MIN_QUOTA_RESERVE)
    result = YoutubeDatalakeSyncService.sync!(min_reserve: min_reserve)
    Rails.logger.info(
      "[YoutubeDatalakeSyncJob] status=#{result[:status]} " \
      "playlists=#{result[:playlists_synced]} videos=#{result[:videos_synced]} " \
      "snapshots=#{result[:snapshots_recorded]} remaining=#{result[:remaining_units]}"
    )
    result
  end
end
