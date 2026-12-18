# frozen_string_literal: true

require "open3"
require "uri"
require "json"

class CanonicalTranscriptionEnqueueService
  def self.enqueue(asset)
    return :dry_run if PipelineConfigService.dry_run? || asset.sidecar_data.to_h.dig("dry_run") == true
    return :missing_video_id unless asset.video_id.present? && !asset.video_id.start_with?("sim_")
    return :invalid_video_id unless asset.video_id.match?(/\A[A-Za-z0-9_-]{11}\z/)

    target = asset.media_target
    primer = [target.publication_context, ("Transcription vocabulary: #{target.transcription_prompt}" if target.transcription_prompt.present?)].compact_blank.join("\n\n")
    video_url = URI::HTTPS.build(
      host: "www.youtube.com",
      path: "/watch",
      query: URI.encode_www_form("v" => asset.video_id)
    ).to_s

    run = if asset.respond_to?(:media_asset_events)
      PanoramicRun.find_by(id: PanoramicTrailService.latest_run_id(asset))
    end

    brain_bin = brain_binary
    if brain_bin
      return enqueue_via_brain(asset, brain_bin, video_url, primer, target, run)
    end

    binary = ingestion_binary
    return :missing_binary unless binary

    enqueue_via_script(binary, video_url, primer, target, run)
  rescue StandardError => e
    Rails.logger.warn("Canonical transcription enqueue failed (#{e.class}): #{e.message}")
    :failed
  end

  def self.enqueue_via_brain(asset, brain_bin, video_url, primer, target, run)
    trace_meta = PanoramicTrailService.trace_metadata(run_id: run&.id)
    payload = {
      source_type: "youtube",
      source_uri: video_url,
      source_id: asset.video_id,
      title: asset.respond_to?(:title) ? asset.title : nil,
      duration_sec: asset.respond_to?(:duration_seconds) ? (asset.duration_seconds || 0).round : 0,
      transcript_text: asset.respond_to?(:transcript_text) ? asset.transcript_text : nil,
      transcript_vtt: asset.respond_to?(:transcript_vtt) ? asset.transcript_vtt : nil,
      profile: PipelineConfigService.transcription_profile,
      force: false,
      primer_text: primer,
      tags: Array(target.tags),
      panoramic_journey_id: run&.journey_id,
      panoramic_run_id: run&.id.to_s,
      panoramic_correlation_id: run&.correlation_id,
      panoramic_workflow_id: run&.workflow_id,
      panoramic_flow_id: run&.flow_id,
      panoramic_run_class: run&.run_class,
      panoramic_started_at: run&.started_at&.iso8601(3),
      traceparent: trace_meta[:traceparent],
      trace_id: trace_meta[:trace_id],
      parent_span_id: trace_meta[:parent_span_id],
      source_snapshot: {
        captured_by: "media-pipeline/local-authoring",
        webpage_url: video_url,
        duration_sec: asset.respond_to?(:duration_seconds) ? (asset.duration_seconds || 0).round : 0
      }
    }.compact

    child_env = { "BUNDLE_GEMFILE" => nil, "BUNDLE_LOCKFILE" => nil, "RUBYOPT" => nil, "BUNDLE_FROZEN" => nil }
      .merge(PanoramicTrailService.subprocess_otel_env(run_id: run&.id))
    command = ["nice", "-n", "15", brain_bin, "ingest-media"]
    output, error, status = Open3.capture3(child_env, *command, stdin_data: payload.to_json, chdir: File.dirname(brain_bin))
    unless status.success?
      log_failure("zdots-brain", status.exitstatus, error)
      exit_status = status.exitstatus
      return exit_status ? "failed_exit_#{exit_status}".to_sym : :failed_abnormally
    end
    return :already_registered if output.include?("[skip]") || output.include?("already queued")

    :submitted
  end
  private_class_method :enqueue_via_brain

  def self.enqueue_via_script(binary, video_url, primer, target, run)
    command = ["nice", "-n", "15", binary, video_url]
    if run
      command.concat(["--journey-id", run.journey_id, "--run-id", run.id.to_s,
        "--correlation-id", run.correlation_id, "--workflow-id", run.workflow_id,
        "--flow-id", run.flow_id, "--run-class", run.run_class,
        "--panoramic-started-at", run.started_at.iso8601(3)])
    end
    command.concat(["--primer-text", primer]) if primer.present?
    command.concat(["--tags", Array(target.tags).join(",")]) if Array(target.tags).any?

    child_env = { "BUNDLE_GEMFILE" => nil, "BUNDLE_LOCKFILE" => nil, "RUBYOPT" => nil, "BUNDLE_FROZEN" => nil }
      .merge(PanoramicTrailService.subprocess_otel_env(run_id: run&.id))
    output, error, status = Open3.capture3(child_env, *command, chdir: File.dirname(binary))
    unless status.success?
      log_failure("zdots-ingest-media", status.exitstatus, error)
      exit_status = status.exitstatus
      return exit_status ? "failed_exit_#{exit_status}".to_sym : :failed_abnormally
    end
    return :already_registered if output.include?("[skip]") || output.include?("already queued")

    :submitted
  end
  private_class_method :enqueue_via_script

  def self.brain_binary
    PipelineConfigService.transcription_binaries.each do |transcriber|
      candidate = File.expand_path("../sbin/zdots-brain", File.dirname(transcriber))
      return candidate if File.file?(candidate) && File.executable?(candidate)
    end
    nil
  end
  private_class_method :brain_binary

  def self.ingestion_binary
    PipelineConfigService.transcription_binaries.each do |transcriber|
      candidate = File.join(File.dirname(transcriber), "zdots-ingest-media")
      return candidate if File.file?(candidate) && File.executable?(candidate)
    end
    nil
  end
  private_class_method :ingestion_binary

  def self.log_failure(tool, exit_status, stderr_text)
    error_class = stderr_text.to_s[/\(([A-Z][A-Za-z0-9:]*Error)\)/, 1] || "unknown"
    Rails.logger.warn("Canonical transcription enqueue failed (tool=#{tool} exit=#{exit_status.inspect} error_class=#{error_class})")
  end
  private_class_method :log_failure
end
