# frozen_string_literal: true

class OperationsController < ApplicationController
  skip_before_action :verify_authenticity_token, only: [:scan, :pause, :resume, :sync_targets, :verify_all_sync]

  def scan
    ScanIntakeQueuesJob.perform_later
    respond_to do |format|
      format.html { redirect_to root_path, notice: "Queue scan initiated." }
      format.json { render json: { status: "enqueued", message: "ScanIntakeQueuesJob scheduled" } }
    end
  end

  def pause
    SolidQueue::Queue.find_by_name("media_processing")&.pause
    respond_to do |format|
      format.html { redirect_to root_path, notice: "Processing queue paused." }
      format.json { render json: { status: "paused", queue: "media_processing" } }
    end
  end

  def resume
    SolidQueue::Queue.find_by_name("media_processing")&.resume
    respond_to do |format|
      format.html { redirect_to root_path, notice: "Processing queue resumed." }
      format.json { render json: { status: "resumed", queue: "media_processing" } }
    end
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
