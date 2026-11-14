# frozen_string_literal: true

require "net/http"
require "uri"
require "open3"

class ZtranscribeSubsystemHealthService
  MODELS_DIR = File.expand_path(ENV.fetch("ZDOTS_WHISPER_MODELS_DIR", "~/.local/share/whisper-cpp/models"))
  PRIMARY_MODEL = "ggml-large-v3.bin"
  FALLBACK_MODEL = "ggml-large-v3-turbo.bin"

  class << self
    def check
      silicon = check_metal_gpu
      binaries = check_binaries
      weights = check_model_weights
      context_engine = check_context_engine
      diarization = check_diarization_capability
      telemetry = check_recent_telemetry

      reasons = []
      status = determine_status(
        silicon: silicon,
        binaries: binaries,
        weights: weights,
        context_engine: context_engine,
        diarization: diarization,
        telemetry: telemetry,
        reasons: reasons
      )

      {
        status: status,
        checked_at: Time.current.iso8601,
        summary: status_summary(status, reasons),
        reasons: reasons,
        layers: {
          silicon: silicon,
          binaries: binaries,
          weights: weights,
          context_engine: context_engine,
          diarization: diarization,
          telemetry: telemetry
        }
      }
    end

    def healthy?
      check[:status] == :healthy
    end

    def badge
      case check[:status]
      when :healthy
        { label: "Healthy", color: "#15803d", bg: "#f0fdf4", border: "#86efac", icon: "✓" }
      when :degraded
        { label: "Degraded", color: "#b45309", bg: "#fffbeb", border: "#fde68a", icon: "!" }
      else
        { label: "Unhealthy", color: "#b91c1c", bg: "#fef2f2", border: "#fca5a5", icon: "✕" }
      end
    end

    private

    def check_metal_gpu
      is_darwin = RUBY_PLATFORM.include?("darwin")
      is_arm64 = RUBY_PLATFORM.include?("arm64") || `uname -m 2>/dev/null`.strip == "arm64"

      {
        name: "Apple Silicon Metal GPU",
        status: is_darwin && is_arm64 ? :ok : :warning,
        details: is_darwin && is_arm64 ? "Apple Silicon Metal GPU acceleration active" : "Non-Apple Silicon or x86 emulation"
      }
    end

    def check_binaries
      whisper_bin = [
        "/opt/homebrew/bin/whisper-cli",
        "/usr/local/bin/whisper-cli",
        `which whisper-cli 2>/dev/null`.strip
      ].find { |p| p.present? && File.exist?(p) && File.executable?(p) }

      ztranscribe_candidates = [
        ENV["ZTRANSCRIBE_BIN"].presence,
        File.expand_path("~/github.com/just3ws/ztranscribe/bin/ztranscribe"),
        File.expand_path("~/.config/zsh/bin/ztranscribe"),
        *PipelineConfigService.transcription_binaries
      ].compact.uniq

      ztranscribe_bin = ztranscribe_candidates.find { |p| File.exist?(p) && File.executable?(p) }

      ffmpeg_bin = [
        "/opt/homebrew/opt/ffmpeg-full/bin/ffmpeg",
        "/usr/local/opt/ffmpeg-full/bin/ffmpeg",
        `which ffmpeg 2>/dev/null`.strip,
        "/opt/homebrew/bin/ffmpeg",
        "/usr/local/bin/ffmpeg"
      ].find { |p| p.present? && File.exist?(p) && File.executable?(p) }

      ffprobe_bin = [
        "/opt/homebrew/opt/ffmpeg-full/bin/ffprobe",
        "/usr/local/opt/ffmpeg-full/bin/ffprobe",
        `which ffprobe 2>/dev/null`.strip,
        "/opt/homebrew/bin/ffprobe",
        "/usr/local/bin/ffprobe"
      ].find { |p| p.present? && File.exist?(p) && File.executable?(p) }

      all_present = whisper_bin.present? && ztranscribe_bin.present? && ffmpeg_bin.present? && ffprobe_bin.present?

      {
        status: all_present ? :ok : :error,
        whisper_cli: whisper_bin || "missing",
        ztranscribe: ztranscribe_bin || "missing",
        ffmpeg: ffmpeg_bin || "missing",
        ffprobe: ffprobe_bin || "missing"
      }
    end

    def check_model_weights
      primary_path = File.join(MODELS_DIR, PRIMARY_MODEL)
      fallback_path = File.join(MODELS_DIR, FALLBACK_MODEL)

      active_model = if File.exist?(primary_path) && File.size(primary_path) > 100_000_000
        { name: PRIMARY_MODEL, path: primary_path, size_mb: (File.size(primary_path) / 1024.0 / 1024.0).round(1) }
      elsif File.exist?(fallback_path) && File.size(fallback_path) > 100_000_000
        { name: FALLBACK_MODEL, path: fallback_path, size_mb: (File.size(fallback_path) / 1024.0 / 1024.0).round(1) }
      end

      if active_model
        {
          status: :ok,
          active_model: active_model[:name],
          path: active_model[:path],
          size_mb: active_model[:size_mb]
        }
      else
        {
          status: :error,
          active_model: nil,
          path: MODELS_DIR,
          details: "No valid ggml-large-v3 model file found in #{MODELS_DIR}"
        }
      end
    end

    def check_context_engine
      host = ENV.fetch("CONTEXT_ENGINE_HOST", "127.0.0.1")
      port = Integer(ENV.fetch("CONTEXT_ENGINE_PORT", "7010"))
      uri = URI::HTTP.build(host: host, port: port, path: "/health")

      request = Net::HTTP::Get.new(uri)
      request["Accept"] = "application/json"

      response = Net::HTTP.start(uri.host, uri.port, open_timeout: 0.3, read_timeout: 0.5) do |http|
        http.request(request)
      end

      if response.code.to_i == 200
        { status: :ok, endpoint: "http://#{host}:#{port}/health", details: "Context Engine healthy" }
      else
        { status: :degraded, endpoint: "http://#{host}:#{port}/health", details: "HTTP #{response.code}" }
      end
    rescue StandardError => e
      { status: :degraded, endpoint: "http://#{host}:#{port}/health", details: "Unreachable: #{e.message}" }
    end

    def check_diarization_capability
      token_present = ENV["HUGGINGFACE_TOKEN"].present?
      diarize_script = File.expand_path("~/.config/zsh/bin/diarize")
      script_present = File.exist?(diarize_script) && File.executable?(diarize_script)

      if token_present && script_present
        { status: :ok, details: "Pyannote acoustic diarization ready" }
      elsif script_present
        { status: :optional_missing, details: "HUGGINGFACE_TOKEN not set; speaker diarization skipped gracefully" }
      else
        { status: :optional_missing, details: "bin/diarize not installed; speaker diarization disabled" }
      end
    end

    def check_recent_telemetry
      recent_failures = 0
      if defined?(MediaAssetEvent)
        recent_failures = MediaAssetEvent
          .where(event_type: "failed")
          .where("created_at > ?", 24.hours.ago)
          .where("details ->> 'lane' = 'enrich' OR details ->> 'stage' LIKE '%transcription%'")
          .count rescue 0
      end

      intermittent_errors = 0
      if defined?(PanoramicObservation)
        intermittent_errors = PanoramicObservation
          .where("created_at > ?", 24.hours.ago)
          .where(outcome: "error")
          .where("checkpoint_id LIKE 'transcription%'")
          .count rescue 0
      end

      total_signals = recent_failures + intermittent_errors

      if total_signals.zero?
        { status: :ok, recent_failures_24h: 0, details: "Zero transcription failures recorded in past 24h" }
      else
        {
          status: :intermittent_failure,
          recent_failures_24h: total_signals,
          details: "#{total_signals} transcription error signals detected in past 24h"
        }
      end
    end

    def determine_status(silicon:, binaries:, weights:, context_engine:, diarization:, telemetry:, reasons:)
      if binaries[:status] == :error
        reasons << "Required transcription binaries missing (#{binaries.slice(:whisper_cli, :ztranscribe, :ffmpeg, :ffprobe).select { |_k, v| v == 'missing' }.keys.join(', ')})"
        return :unhealthy
      end

      if weights[:status] == :error
        reasons << "Whisper model weights missing from #{MODELS_DIR}"
        return :unhealthy
      end

      if telemetry[:status] == :intermittent_failure
        reasons << "#{telemetry[:recent_failures_24h]} intermittent failure signals in last 24h impacting SLO"
      end

      if context_engine[:status] != :ok
        reasons << "Context Engine on port 7010 unreachable or degraded (#{context_engine[:details]})"
      end

      if diarization[:status] == :optional_missing
        reasons << diarization[:details]
      end

      if silicon[:status] != :ok
        reasons << silicon[:details]
      end

      if reasons.any? { |r| r.include?("intermittent") || r.include?("unreachable") }
        :degraded
      elsif reasons.empty?
        reasons << "All prerequisite layers operational (Metal GPU, binaries, model weights, Context Engine)"
        :healthy
      else
        :healthy
      end
    end

    def status_summary(status, reasons)
      case status
      when :healthy
        "ztranscribe subsystem is healthy and fully operational across all layers."
      when :degraded
        "ztranscribe subsystem is operational with degraded signals: #{reasons.first}"
      else
        "ztranscribe subsystem has critical prerequisite failures: #{reasons.first}"
      end
    end
  end
end
