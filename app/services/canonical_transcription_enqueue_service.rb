# frozen_string_literal: true

require "open3"

class CanonicalTranscriptionEnqueueService
  def self.enqueue(asset)
    return :dry_run if ENV["PIPELINE_DRY_RUN"] == "true" || asset.sidecar_data.to_h.dig("dry_run") == true
    return :missing_video_id unless asset.video_id.present? && !asset.video_id.start_with?("sim_")

    binary = ingestion_binary
    return :missing_binary unless binary

    target = asset.media_target
    primer = [target.publication_context, ("Transcription vocabulary: #{target.transcription_prompt}" if target.transcription_prompt.present?)].compact_blank.join("\n\n")
    command = ["nice", "-n", "15", binary, "https://www.youtube.com/watch?v=#{asset.video_id}"]
    command.concat(["--primer-text", primer]) if primer.present?
    command.concat(["--tags", Array(target.tags).join(",")]) if Array(target.tags).any?

    output, _error, status = Open3.capture3(*command)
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
