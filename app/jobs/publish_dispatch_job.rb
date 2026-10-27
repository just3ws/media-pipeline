# frozen_string_literal: true

class PublishDispatchJob < ApplicationJob
  queue_as :default
  limits_concurrency to: 1, key: -> { "publish_dispatch_global" }

  def perform
    # 1. Sweep expired quota cooldowns if any
    YoutubeQuotaService.unblock_expired_assets!

    # 2. Check quota cooldown and budget
    if YoutubeQuotaService.in_cooldown?
      Rails.logger.info("PublishDispatchJob: YouTube API quota cooldown active until 2:00 AM CT. Halting dispatch.")
      return 0
    end

    unless YoutubeQuotaService.can_afford?(:publish)
      Rails.logger.info("PublishDispatchJob: Insufficient daily quota budget (#{YoutubeQuotaService.remaining_units} units remaining). Halting dispatch.")
      return 0
    end

    # 3. Check if a publish job is already in flight (WIP limit 1)
    if publish_in_flight?
      Rails.logger.info("PublishDispatchJob: Publish job already active or claimed in Solid Queue. WIP limit (1) enforced.")
      return 0
    end

    # 4. Find the oldest enriched asset ready for publication
    candidate = MediaAsset.publish_ready.first
    unless candidate
      Rails.logger.debug("PublishDispatchJob: No enriched assets ready for publication.")
      return 0
    end

    Rails.logger.info("PublishDispatchJob: Dispatching Asset #{candidate.id} (#{candidate.filename}) to PublishMediaAssetJob.")
    PublishMediaAssetJob.perform_later(candidate.id)
    1
  end

  private

  def publish_in_flight?
    return true if MediaAsset.publish_in_flight.exists?

    active_job_ids = SolidQueue::ClaimedExecution.joins(:job).where(solid_queue_jobs: { queue_name: "media_publish" }).pluck(:job_id) +
                     SolidQueue::ReadyExecution.joins(:job).where(solid_queue_jobs: { queue_name: "media_publish" }).pluck(:job_id)

    return false if active_job_ids.empty?

    SolidQueue::Job.where(id: active_job_ids).any? do |job|
      asset_id = job.arguments&.dig("arguments", 0) || job.arguments&.first
      next true unless asset_id

      asset = MediaAsset.find_by(id: asset_id)
      !asset || asset.publishing? || asset.uploaded?
    end
  end
end
