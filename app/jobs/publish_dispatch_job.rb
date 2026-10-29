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

    return true if SolidQueue::ClaimedExecution.joins(:job)
      .where(solid_queue_jobs: { queue_name: PipelineConfigService.publish_queue }).exists?

    # Ready/scheduled duplicates for completed or operator-blocked assets must
    # not hold the global publish lane forever. Unknown job arguments remain a
    # conservative WIP hold.
    SolidQueue::Job.where(queue_name: PipelineConfigService.publish_queue, finished_at: nil).any? do |job|
      arguments = job.arguments
      asset_id = if arguments.is_a?(Hash)
                   Array(arguments["arguments"]).first
      else
                   Array(arguments).first
      end
      next true if asset_id.blank?

      MediaAsset.where(id: asset_id, status: %i[enriched publishing uploaded failed]).exists?
    end
  end
end
