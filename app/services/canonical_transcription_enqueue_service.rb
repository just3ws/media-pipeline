# frozen_string_literal: true

require "open3"
require "uri"

class CanonicalTranscriptionEnqueueService
  def self.enqueue(asset)
    return :dry_run if ENV["PIPELINE_DRY_RUN"] == "true" || asset.sidecar_data.to_h.dig("dry_run") == true
    return :missing_video_id unless asset.video_id.present? && !asset.video_id.start_with?("sim_")
    return :invalid_video_id unless asset.video_id.match?(/\A[A-Za-z0-9_-]{11}\z/)

    binary = ingestion_binary
    return :missing_binary unless binary

    target = asset.media_target
    primer = [target.publication_context, ("Transcription vocabulary: #{target.transcription_prompt}" if target.transcription_prompt.present?)].compact_blank.join("\n\n")
    video_url = URI::HTTPS.build(
      host: "www.youtube.com",
      path: "/watch",
      query: URI.encode_www_form("v" => asset.video_id)
    ).to_s
    command = ["nice", "-n", "15", binary, video_url]
    run = if asset.respond_to?(:media_asset_events)
      PanoramicRun.find_by(id: PanoramicTrailService.latest_run_id(asset))
    end
    if run
      command.concat(["--journey-id", run.journey_id, "--run-id", run.id.to_s,
        "--correlation-id", run.correlation_id, "--workflow-id", run.workflow_id,
        "--flow-id", run.flow_id, "--run-class", run.run_class,
        "--panoramic-started-at", run.started_at.iso8601(3)])
    end
    command.concat(["--primer-text", primer]) if primer.present?
    command.concat(["--tags", Array(target.tags).join(",")]) if Array(target.tags).any?

    # The transcription CLI owns a different Ruby bundle. Inheriting Rails'
    # BUNDLE_GEMFILE/RUBYOPT makes the child resolve against this app's lock,
    # so it may fail before its own pinned-Ruby launcher can take over.
    child_env = { "BUNDLE_GEMFILE" => nil, "RUBYOPT" => nil, "BUNDLE_FROZEN" => nil }
    output, _error, status = Open3.capture3(child_env, *command, chdir: File.dirname(binary))
    unless status.success?
      exit_status = status.exitstatus
      return exit_status ? "failed_exit_#{exit_status}".to_sym : :failed_abnormally
    end
    return :already_registered if output.include?("[skip]") || output.include?("already queued")

    :submitted
  rescue StandardError => e
    Rails.logger.warn("Canonical transcription enqueue failed (#{e.class}).")
    :failed
  end

  def self.ingestion_binary
    PipelineConfigService.transcription_binaries.each do |transcriber|
      candidate = File.join(File.dirname(transcriber), "zdots-ingest-media")
      return candidate if File.file?(candidate) && File.executable?(candidate)
    end
    nil
  end
  private_class_method :ingestion_binary
end
