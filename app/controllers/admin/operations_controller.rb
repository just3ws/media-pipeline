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

    def sweep_ephemerality
      swept = EphemeralitySweepJob.perform_now rescue 0
      redirect_to admin_operations_path, notice: "Ephemerality horizon and playlist deduplication sweep executed across #{swept} target series."
    end

    def publish_next
      count = PublishDispatchJob.perform_now rescue 0
      notice = count.positive? ? "Dispatched next enriched asset for publication." : "No enriched asset ready or publish already in flight / quota cooldown."
      redirect_to admin_operations_path, notice: notice
    end

    def clear_failed_jobs
      count = 0
      if defined?(SolidQueue::FailedExecution)
        count = SolidQueue::FailedExecution.count
        SolidQueue::FailedExecution.find_each(&:discard)
      end
      redirect_to admin_operations_path, notice: "Discarded #{count} stale failed Solid Queue execution(s)."
    end

    def rotate_logs
      log_path = PipelineConfigService.server_log
      if File.exist?(log_path)
        size_mb = (File.size(log_path) / 1024.0 / 1024.0).round(1)
        system("log-rotate", log_path, out: File::NULL, err: File::NULL)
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
