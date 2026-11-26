# frozen_string_literal: true

class OperationsController < ApplicationController
  skip_before_action :verify_authenticity_token, only: [
    :scan, :pause, :resume, :requeue, :requeue_all_failed,
    :enqueue_staged, :enqueue_all_staged, :sync_targets, :verify_all_sync,
    :generate_report, :sync_datalake
  ]

  def scan
    ScanIntakeQueuesJob.perform_later
    respond_to do |format|
      format.html { redirect_to root_path, notice: "Queue scan initiated." }
      format.json { render json: { status: "enqueued", message: "ScanIntakeQueuesJob scheduled" } }
    end
  end

  def pause
    PipelineConfigService.lane_queues.each do |q_name|
      SolidQueue::Queue.find_by_name(q_name)&.pause
    end
    respond_to do |format|
      format.html { redirect_to root_path, notice: "Processing and publishing queues paused." }
      format.json { render json: { status: "paused", queues: PipelineConfigService.lane_queues } }
    end
  end

  def resume
    PipelineConfigService.lane_queues.each do |q_name|
      SolidQueue::Queue.find_by_name(q_name)&.resume
    end
    respond_to do |format|
      format.html { redirect_to root_path, notice: "Processing and publishing queues resumed." }
      format.json { render json: { status: "resumed", queues: PipelineConfigService.lane_queues } }
    end
  end

  def generate_report
    target_date = if params[:date].present?
                    Date.parse(params[:date].to_s) rescue Date.current
    else
                    Date.current
    end
    report = DailyActivityReportService.generate_report(target_date)
    respond_to do |format|
      format.html { redirect_to root_path(anchor: "reports"), notice: "Daily activity report for #{report.report_date} generated." }
      format.json { render json: { status: "generated", report: report.as_json } }
    end
  end

  def sync_datalake
    result = YoutubeDatalakeSyncService.sync!
    notice = if result[:status] == "skipped_quota"
      "Datalake sync skipped: #{result[:remaining_units]} quota units remaining (reserve: #{result[:min_reserve]})."
    else
      "Datalake synced: #{result[:videos_synced]} videos, #{result[:playlists_synced]} playlists, #{result[:snapshots_recorded]} snapshots."
    end
    respond_to do |format|
      format.html { redirect_to root_path(anchor: "datalake"), notice: notice }
      format.json { render json: result }
    end
  end

  def requeue
    asset = MediaAsset.find(params[:id])
    res = PipelineOperationsService.retry_asset(asset.id)
    unless [:publish_resumed, :publish_dispatched].include?(res[:status])
      asset.restore_to_pending!
      asset.update!(status: :pending, error_message: nil, error_context: nil)
      asset.record_event!("requeued", from_status: "failed", to_status: "pending")
      if !MediaAsset.where(status: :processing).exists? && !SolidQueue::Job.where(queue_name: "media_processing", finished_at: nil).exists?
        ProcessMediaAssetJob.perform_later(asset.id)
      else
        ScanIntakeQueuesJob.perform_later
      end
    end

    respond_to do |format|
      format.html { redirect_to root_path(anchor: "queue"), notice: "Asset #{asset.filename} requeued (#{res[:message]})." }
      format.json { render json: { status: "requeued", strategy: res[:status], id: asset.id, filename: asset.filename } }
    end
  rescue ArgumentError => e
    asset.restore_to_pending!
    asset.update!(status: :pending, error_message: nil, error_context: nil)
    asset.record_event!("requeued", from_status: "failed", to_status: "pending")
    if !MediaAsset.where(status: :processing).exists? && !SolidQueue::Job.where(queue_name: "media_processing", finished_at: nil).exists?
      ProcessMediaAssetJob.perform_later(asset.id)
    else
      ScanIntakeQueuesJob.perform_later
    end
    respond_to do |format|
      format.html { redirect_to root_path(anchor: "queue"), notice: "Asset #{asset.filename} requeued to pending (#{e.message})." }
      format.json { render json: { status: "requeued", id: asset.id, filename: asset.filename } }
    end
  end

  def requeue_all_failed
    count = MediaAsset.where(status: :failed).count
    MediaAsset.where(status: :failed).find_each do |asset|
      res = PipelineOperationsService.retry_asset(asset.id) rescue nil
      next if res && [:publish_resumed, :publish_dispatched].include?(res[:status])

      asset.restore_to_pending!
      asset.update!(status: :pending, error_message: nil, error_context: nil)
      asset.record_event!("requeued", from_status: "failed", to_status: "pending")
    end
    ScanIntakeQueuesJob.perform_later if count.positive?
    respond_to do |format|
      format.html { redirect_to root_path(anchor: "queue"), notice: "#{count} failed asset(s) requeued." }
      format.json { render json: { status: "requeued_all", count: count } }
    end
  end

  def enqueue_staged
    result = StagingPromotionService.promote(
      filename: params[:filename],
      file_path: params[:file_path],
      target_slug: params[:target_slug]
    )
    respond_to do |format|
      format.html { redirect_to root_path(anchor: "queue"), notice: "Started hydration for #{result[:filename]}. It will enter pending after verification." }
      format.json { render json: result }
    end
  rescue StandardError => e
    respond_to do |format|
      format.html { redirect_to root_path(anchor: "queue"), alert: "Failed to enqueue staged file: #{e.message}" }
      format.json { render json: { status: "error", error: e.message }, status: :unprocessable_entity }
    end
  end

  def enqueue_all_staged
    result = StagingPromotionService.promote_all(target_slug: params[:target_slug])
    msg = "#{result[:promoted_count]} staged video(s) moved to hydration for verification."
    respond_to do |format|
      format.html { redirect_to root_path(anchor: "queue"), notice: msg }
      format.json { render json: result }
    end
  rescue StandardError => e
    respond_to do |format|
      format.html { redirect_to root_path(anchor: "queue"), alert: "Failed to enqueue all staged files: #{e.message}" }
      format.json { render json: { status: "error", error: e.message }, status: :unprocessable_entity }
    end
  end

  def staged_report
    report = StagingPromotionService.inspect_file(
      filename: params[:filename],
      file_path: params[:file_path],
      target_slug: params[:target_slug]
    )
    if report
      render json: report
    else
      render json: { error: "Staged file not found" }, status: :not_found
    end
  end

  def asset_report
    asset = MediaAsset.includes(:media_target, :media_asset_events).find(params[:id])
    report = {
      id: asset.id,
      filename: asset.filename,
      title: asset.title.presence || asset.filename,
      status: asset.status,
      file_path: asset.file_path,
      target_slug: asset.media_target&.slug,
      target_series_name: asset.media_target&.series_name,
      playlist_id: asset.youtube_playlist_id || asset.media_target&.playlist_id,
      video_id: asset.video_id,
      youtube_url: asset.video_id.present? ? "https://www.youtube.com/watch?v=#{asset.video_id}" : nil,
      file_size_bytes: asset.file_size_bytes || (File.size(asset.file_path) rescue 0),
      duration_seconds: asset.duration_seconds,
      duration_formatted: asset.duration_seconds ? "#{asset.duration_seconds / 60}:#{(asset.duration_seconds % 60).to_s.rjust(2, '0')}" : nil,
      error_message: asset.error_message,
      error_context: asset.error_context,
      summary_badges: PipelineStatusService.build_substate_badges(asset),
      created_at: asset.created_at.iso8601,
      updated_at: asset.updated_at.iso8601,
      events: asset.media_asset_events.order(created_at: :asc).map do |ev|
        {
          id: ev.id,
          event_type: ev.event_type,
          from_status: ev.from_status,
          to_status: ev.to_status,
          duration_ms: ev.duration_ms,
          details: ev.details || {},
          created_at: ev.created_at.iso8601
        }
      end
    }

    render json: report
  end

  def sync_targets
    TargetSyncService.sync
    respond_to do |format|
      format.html { redirect_to root_path, notice: "Targets synced from canonical source." }
      format.json { render json: { status: "ok", count: MediaTarget.count } }
    end
  end

  def verify_all_sync
    ValidateSyncStateJob.perform_later
    respond_to do |format|
      format.html { redirect_to root_path(anchor: "status"), notice: "Catalog sync verification job enqueued." }
      format.json { render json: { status: "enqueued", message: "ValidateSyncStateJob scheduled" } }
    end
  end
end
