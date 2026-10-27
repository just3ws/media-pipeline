# frozen_string_literal: true

require "fileutils"

# Shared terminal-failure handling for both conveyor lanes: classify the error,
# move the master to failed/, write the operator error log, and record the event.
module MediaLaneFailure
  extend ActiveSupport::Concern

  private

  def mark_lane_failed!(asset, error, from_status:, lane:)
    triage = PipelineClassifierService.classify_error_triage(error.message, backtrace: error.backtrace)
    asset.update(
      status: :failed,
      error_message: error.message,
      error_context: error.backtrace&.take(15)&.join("\n")
    )
    failed_path = asset.transition_queue_dir!("failed")
    if failed_path.present? && File.exist?(failed_path)
      err_log = File.join(File.dirname(failed_path), "#{asset.filename}.error.log")
      File.write(err_log, "Failed at: #{Time.current.iso8601}\nLane: #{lane}\nTriage: #{triage[:decision]} (#{(triage[:confidence] * 100).round(1)}%)\n" \
                          "Remediation: #{triage[:remediation]}\nError: #{error.message}\n\nBacktrace:\n#{error.backtrace&.take(20)&.join("\n")}\n")
    end
    asset.record_event!("failed", from_status: from_status, to_status: "failed", details: {
      "lane" => lane.to_s,
      "error" => error.message,
      "triage" => triage[:decision],
      "confidence" => triage[:confidence],
      "remediation" => triage[:remediation]
    })
    triage
  end

  def scrub_scratch!(asset)
    scratch_dir = Rails.root.join("tmp/scratch/#{File.basename(asset.filename, '.*')}")
    FileUtils.rm_rf(scratch_dir) if Dir.exist?(scratch_dir)
  end
end
