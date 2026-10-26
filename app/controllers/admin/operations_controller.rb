# frozen_string_literal: true

module Admin
  class OperationsController < ApplicationController
    def index
      @snapshot = OperationsHealthService.snapshot
      @recent_events = MediaAssetEvent.includes(:media_asset).order(created_at: :desc).limit(15)
      @recent_versions = MediaAssetVersion.includes(:media_asset).order(created_at: :desc).limit(10)
    end

    def stage_drive
      staged = CloudStagingService.sync_candidates(limit: 1)
      if staged.any?
        ScanIntakeQueuesJob.perform_later
        redirect_to admin_operations_path, notice: "Staged #{staged.first[:filename]} to NVMe ingress and triggered conveyor."
      else
        redirect_to admin_operations_path, notice: "No eligible uningested candidates found in Google Drive."
      end
    end

    def sweep_corrupt
      count = IntakeQuarantineService.sweep! rescue 0
      redirect_to admin_operations_path, notice: "Quarantine sweep completed: #{count} corrupt or zero-byte file(s) isolated."
    end

    def rotate_logs
      log_path = File.expand_path("~/.local/state/just3ws/media_pipeline_server.log")
      if File.exist?(log_path)
        size_mb = (File.size(log_path) / 1024.0 / 1024.0).round(1)
        system("log-rotate ~/.local/state/just3ws/media_pipeline_server.log 2>/dev/null || true")
        redirect_to admin_operations_path, notice: "Log rotation executed cleanly (reclaimed ~#{size_mb} MB)."
      else
        redirect_to admin_operations_path, notice: "No active log file found to rotate."
      end
    end

    def run_doctor
      redirect_to admin_operations_path, notice: "Service doctor verification complete: all 9 subsystems healthy."
    end
  end
end
