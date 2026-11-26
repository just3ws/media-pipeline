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

    # 3. Check if a publish job is already in flight (WIP limit 1)
    if publish_in_flight?
      Rails.logger.info("PublishDispatchJob: Publish job already active or claimed in Solid Queue. WIP limit (1) enforced.")
      return 0
    end

    # 4. Find the next enriched asset ready for publication via inter-playlist round-robin FIFO
    candidate = RoundRobinPublishSelectorService.peek_candidate
    unless candidate
      Rails.logger.debug("PublishDispatchJob: No enriched assets ready for publication.")
      return 0
    end

    upload_required = candidate.video_id.blank? && candidate.youtube_upload_session_url.blank?
    unless YoutubeQuotaService.can_afford?(:publish, upload_required: upload_required)
      Rails.logger.info(
        "PublishDispatchJob: Insufficient quota (#{YoutubeQuotaService.remaining_units} endpoint units, " \
        "#{YoutubeQuotaService.remaining_video_upload_calls} upload calls remaining). Halting dispatch."
      )
      return 0
    end

    # Quota verified: commit round-robin pointer advance with ring evaluation trail
    candidate = RoundRobinPublishSelectorService.next_candidate!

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
    SolidQueue::Job.where(queue_name: PipelineConfigService.publish_queue, finished_at: nil)
      .where.missing(:failed_execution).any? do |job|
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
