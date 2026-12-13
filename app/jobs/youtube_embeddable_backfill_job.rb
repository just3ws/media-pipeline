# frozen_string_literal: true

# Scheduled quota-safe backfill ensuring YouTube videos embedded on just3ws.github.io
# have status.embeddable=true, prioritized by The Sound Above episode order.
class YoutubeEmbeddableBackfillJob < ApplicationJob
  queue_as :default
  limits_concurrency to: 1, key: -> { "youtube_embeddable_backfill" }, duration: 30.minutes

  def perform(
    dry_run: false,
    batch_limit: PipelineConfigService.drift_batch_limit,
    min_quota_reserve: PipelineConfigService.drift_min_quota_reserve
  )
    YoutubeEmbeddableBackfillService.new(
      batch_limit: batch_limit,
      min_quota_reserve: min_quota_reserve
    ).call(dry_run: dry_run)
  end
end
