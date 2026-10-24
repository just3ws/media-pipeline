# frozen_string_literal: true

class OperationsController < ApplicationController
  skip_before_action :verify_authenticity_token, only: [:scan, :sync_targets]

  def scan
    ScanIntakeQueuesJob.perform_later
    respond_to do |format|
      format.html { redirect_to root_path, notice: "Queue scan initiated." }
      format.json { render json: { status: "enqueued", message: "ScanIntakeQueuesJob scheduled" } }
    end
  end

  def sync_targets
    TargetSyncService.sync
    respond_to do |format|
      format.html { redirect_to root_path, notice: "Targets synced from canonical source." }
      format.json { render json: { status: "ok", count: MediaTarget.count } }
    end
  end
end
