# frozen_string_literal: true

# Scheduled multi-day reconciliation job that imports refreshed metadata from
# just3ws.github.io/_data/video_assets.yml and pushes highest-impact YouTube
# updates first until all owned videos are synced or daily quota reserve is hit.
class SiteVideoMetadataSyncJob < ApplicationJob
  queue_as :default
  limits_concurrency to: 1, key: -> { "site_video_metadata_sync" }, duration: 45.minutes

  def perform(
    dry_run: false,
    push_youtube: true,
    include_recording_details: true,
    batch_limit: nil,
    min_quota_reserve: PipelineConfigService.drift_min_quota_reserve
  )
    result = SiteVideoAssetsImportService.new(min_quota_reserve: min_quota_reserve).call(
      dry_run: dry_run,
      push_youtube: push_youtube,
      include_recording_details: include_recording_details,
      batch_limit: batch_limit
    )

    Rails.logger.info(
      "SiteVideoMetadataSyncJob: db_updated=#{result[:db_updated]} " \
      "youtube_updated=#{result[:youtube_updated]} playlists_added=#{result[:playlists_added]} " \
      "remaining=#{result[:remaining_videos]} quota_stopped=#{result[:quota_stopped]} " \
      "errors=#{result[:errors].size}"
    )
    result
  end
end
