# frozen_string_literal: true

require "fileutils"

# Shared terminal-failure handling for both conveyor lanes: classify the error,
# move the master to failed/, write the operator error log, and record the event.
module MediaLaneFailure
  extend ActiveSupport::Concern

  private

  def mark_lane_failed!(asset, error, from_status:, lane:)
    diagnostic_backtrace = useful_backtrace(error.backtrace)
    triage = PipelineClassifierService.classify_error_triage(error.message, backtrace: diagnostic_backtrace)
    slug = asset.media_target&.slug || "global"
    error_uri = "maildir://#{slug}/failed/.error.log"
    PanoramicTrailService.set_process_context(media_asset_id: asset.id, boundary_uri: error_uri)
    Rails.error.report(
      error,
      handled: true,
      severity: :error,
      context: { media_asset_id: asset.id, lane: lane.to_s, triage: triage[:decision], boundary_uri: error_uri },
      source: "media_lane_failure"
    )
    asset.update(
      status: :failed,
      error_message: error.message,
      error_context: diagnostic_backtrace.join("\n")
    )
    failed_path = asset.transition_queue_dir!("failed")
    if failed_path.present? && File.exist?(failed_path)
      err_log = File.join(File.dirname(failed_path), "#{asset.filename}.error.log")
      content = "Failed at: #{Time.current.iso8601}\nLane: #{lane}\nTriage: #{triage[:decision]}\n" \
                "Basis: #{triage[:rationale]}\nRemediation: #{triage[:remediation]}\nError: #{error.message}\n\n" \
                "Backtrace:\n#{diagnostic_backtrace.join("\n")}\n"
      write_error_log_resilient(err_log, content)
    end
    asset.record_event!("failed", from_status: from_status, to_status: "failed", details: {
      "lane" => lane.to_s,
      "error" => error.message,
      "triage" => triage[:decision],
      "triage_rules" => triage[:matched_rules],
      "triage_rationale" => triage[:rationale],
      "remediation" => triage[:remediation]
    })
    triage
  end

  def useful_backtrace(backtrace)
    frames = Array(backtrace)
    app_frames = frames.select { |frame| frame.match?(%r{/(?:app|lib)/}) }.first(12)
    (frames.first(8) + app_frames).uniq.first(20)
  end

  def scrub_scratch!(asset)
    scratch_dir = Rails.root.join("tmp/scratch/#{File.basename(asset.filename, '.*')}")
    FileUtils.rm_rf(scratch_dir) if Dir.exist?(scratch_dir)
  end

  def write_error_log_resilient(path, content, max_attempts: 3)
    attempts = 0
    begin
      attempts += 1
      File.write(path, content)
    rescue Errno::EDEADLK, Errno::ETIMEDOUT => e
      if attempts < max_attempts
        OtelMetricsService.record_fileprovider_retry(operation: "write_error_log")
        sleep(0.25 * (2**(attempts - 1)))
        retry
      end
      Rails.error.report(e, handled: true, severity: :warning, context: { path: path.to_s }, source: "media_lane_failure")
      Rails.logger.warn("MediaLaneFailure: skipped .error.log write (#{e.message})")
    rescue Errno::EPERM => e
      Rails.error.report(e, handled: true, severity: :warning, context: { path: path.to_s }, source: "media_lane_failure")
      Rails.logger.warn("MediaLaneFailure: skipped .error.log write (#{e.message})")
    end
  end
end
