# frozen_string_literal: true

class MediaInterruptionRecoveryService
  def self.call(asset, source: "dashboard")
    asset.with_lock do
      raise ArgumentError, "Only interrupted active work can be recovered." unless %w[hydrating processing enriching publishing uploaded].include?(asset.status)
      claimed = SolidQueue::ClaimedExecution.includes(:job).any? { |execution| asset_job?(execution.job, asset) }
      raise ArgumentError, "A worker still owns this asset; wait for shutdown or pruning." if claimed

      interrupted = asset.media_asset_events.where(event_type: "worker_interrupted").where("created_at >= ?", asset.updated_at).exists?
      abandoned = SolidQueue::FailedExecution.includes(:job).any? { |execution| asset_job?(execution.job, asset) }
      raise ArgumentError, "No interruption or abandoned execution evidence exists." unless interrupted || abandoned

      previous = asset.status
      if %w[publishing uploaded].include?(previous) && asset.video_id.blank? && asset.youtube_upload_session_url.blank?
        asset.update!(status: :blocked, error_message: "Interrupted upload: verify the remote outcome before retrying.")
        asset.record_event!("interrupted_upload_requires_reconciliation", from_status: previous, to_status: "blocked", details: { "source" => source, "reason_code" => "worker_interrupted" })
      elsif %w[publishing uploaded].include?(previous) && asset.video_id.blank?
        asset.update!(status: :publishing, error_message: nil, error_context: nil)
        asset.record_event!("interrupted_upload_resumed", from_status: previous, to_status: "publishing", details: { "source" => source, "session_retained" => true })
        PublishMediaAssetJob.perform_later(asset.id)
      else
        asset.update!(status: asset.video_id.present? ? :uploaded : :hydrating, error_message: nil, error_context: nil)
        asset.record_event!("interrupted_work_recovered", from_status: previous, to_status: asset.status, details: { "source" => source, "reason_code" => "worker_interrupted" })
        if asset.video_id.present?
          PublishMediaAssetJob.perform_later(asset.id)
        else
          HydrateMediaAssetJob.perform_later(asset.id)
        end
      end
    end
    asset
  end

  def self.asset_job?(job, asset)
    PipelineConfigService.lane_queues.include?(job.queue_name) && job.arguments.to_h.fetch("arguments", []).first.to_s == asset.id.to_s
  end
  private_class_method :asset_job?
end
