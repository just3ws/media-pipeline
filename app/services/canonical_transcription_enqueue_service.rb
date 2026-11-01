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
    command.concat(["--primer-text", primer]) if primer.present?
    command.concat(["--tags", Array(target.tags).join(",")]) if Array(target.tags).any?

    # The transcription CLI owns a different Ruby bundle. Inheriting Rails'
    # BUNDLE_GEMFILE/RUBYOPT makes the child resolve against this app's lock,
    # so it may fail before its own pinned-Ruby launcher can take over.
    child_env = { "BUNDLE_GEMFILE" => nil, "RUBYOPT" => nil, "BUNDLE_FROZEN" => nil }
    output, _error, status = Open3.capture3(child_env, *command, chdir: File.dirname(binary))
    return :failed unless status.success?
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
