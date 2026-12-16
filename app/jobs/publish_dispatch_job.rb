# frozen_string_literal: true

class PublishDispatchJob < ApplicationJob
  queue_as :default
  limits_concurrency to: 1, key: -> { "publish_dispatch_global" }

  ORPHANED_PUBLISH_GRACE_PERIOD = 10.minutes

  def perform
    # 1. Sweep expired quota cooldowns if any
    YoutubeQuotaService.unblock_expired_assets!

    # 2. Recover any stale publishing/uploaded rows whose worker job was pruned/lost
    reconcile_orphaned_publish_assets!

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

    run_id = PanoramicTrailService.ensure_run!(
      asset: candidate,
      trigger: "publish_dispatch_selected",
      boundary_uri: "maildir://#{candidate.media_target&.slug || 'global'}/enriched"
    )
    if run_id
      PanoramicTrailService.checkpoint!(
        asset: candidate,
        run_id: run_id,
        point_id: "publication.round_robin_gate",
        stage: "publication",
        component: "round_robin_selector",
        outcome: "released",
        boundary_role: "handoff",
        boundary_uri: "solid_queue://media_publish/PublishMediaAssetJob",
        details: { "component_status" => "candidate_selected" }
      )
    end

    Rails.logger.info("PublishDispatchJob: Dispatching Asset #{candidate.id} (#{candidate.filename}) to PublishMediaAssetJob.")
    PublishMediaAssetJob.perform_later(candidate.id)
    1
  end

  private

  def reconcile_orphaned_publish_assets!
    stale_assets = MediaAsset.publish_in_flight.where("updated_at < ?", ORPHANED_PUBLISH_GRACE_PERIOD.ago)
    return if stale_assets.none?

    active_ids = active_publish_job_asset_ids
    stale_assets.find_each do |asset|
      next if active_ids.include?(asset.id)

      asset.with_lock do
        asset.reload
        next unless asset.publishing? || asset.uploaded?

        previous_status = asset.status
        if asset.video_id.blank? && asset.youtube_upload_session_url.blank?
          asset.update!(status: :enriched, error_message: nil, error_context: nil)
          asset.record_event!("publication_lane_recovered", from_status: previous_status, to_status: "enriched",
            details: { "reason" => "orphaned_publish_without_active_job" })
        else
          asset.update!(
            status: :failed,
            error_message: "Publish job was pruned or lost while upload session or remote video was active; reconcile before retrying.",
            error_context: nil
          )
          asset.record_event!("publication_lane_reconciliation_required", from_status: previous_status, to_status: "failed",
            details: {
              "reason" => "orphaned_publish_with_remote_state",
              "video_id_present" => asset.video_id.present?,
              "upload_session_present" => asset.youtube_upload_session_url.present?
            })
        end
      end
    end
  end

  def active_publish_job_asset_ids
    claimed_ids = SolidQueue::ClaimedExecution.joins(:job)
      .where(solid_queue_jobs: { queue_name: PipelineConfigService.publish_queue })
      .filter_map { |exec| extract_asset_id(exec.job.arguments) }
    queued_ids = SolidQueue::Job.where(queue_name: PipelineConfigService.publish_queue, finished_at: nil)
      .where.missing(:failed_execution)
      .filter_map { |job| extract_asset_id(job.arguments) }
    (claimed_ids + queued_ids).uniq
  end

  def extract_asset_id(arguments)
    if arguments.is_a?(Hash)
      Array(arguments["arguments"]).first
    else
      Array(arguments).first
    end
  end

  def publish_in_flight?
    return true if MediaAsset.publish_in_flight.exists?

    return true if SolidQueue::ClaimedExecution.joins(:job)
      .where(solid_queue_jobs: { queue_name: PipelineConfigService.publish_queue }).exists?

    # Ready/scheduled duplicates for completed or operator-blocked assets must
    # not hold the global publish lane forever. Unknown job arguments remain a
    # conservative WIP hold.
    SolidQueue::Job.where(queue_name: PipelineConfigService.publish_queue, finished_at: nil)
      .where.missing(:failed_execution).any? do |job|
      asset_id = extract_asset_id(job.arguments)
      next true if asset_id.blank?

      MediaAsset.where(id: asset_id, status: %i[enriched publishing uploaded failed]).exists?
    end
  end
end
