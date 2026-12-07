# frozen_string_literal: true

# Thin, fail-safe wrapper around OpenTelemetry Metrics and Logs SDKs so domain
# services can emit counters, histograms, gauges, and trace-correlated logs
# without coupling to SDK internals or failing when the collector is offline.
class OtelMetricsService
  METER_NAME = "media-pipeline"
  LOGGER_NAME = "media-pipeline"

  class << self
    def record_quota_spend(units:, remaining_units:, operation: nil)
      return unless enabled?

      attrs = { "operation" => (operation || "unknown").to_s }
      counter("youtube.quota.units_spent", unit: "1", description: "YouTube API quota units spent")
        .add(units.to_i, attributes: attrs)
      gauge("youtube.quota.remaining_units", unit: "1", description: "Remaining daily YouTube API quota units")
        .record(remaining_units.to_i)
    rescue StandardError
      nil
    end

    def record_av_grade(status:, lufs: nil)
      return unless enabled?

      counter("media_pipeline.av_grade.result", unit: "1", description: "AV auto-grade outcomes")
        .add(1, attributes: { "status" => status.to_s })
      if lufs.is_a?(Numeric) && lufs.finite?
        histogram("media_pipeline.av_grade.lufs", unit: "LUFS", description: "Integrated loudness of graded media")
          .record(lufs.to_f)
      end
    rescue StandardError
      nil
    end

    def record_fileprovider_retry(operation:)
      return unless enabled?

      counter("media_pipeline.fileprovider.lock_retries", unit: "1", description: "Apple FileProvider EDEADLK/ETIMEDOUT retries")
        .add(1, attributes: { "operation" => operation.to_s })
    rescue StandardError
      nil
    end

    def record_transcription_rtf(elapsed_seconds:, audio_duration_seconds:)
      return unless enabled?
      return unless audio_duration_seconds.to_f.positive?

      rtf = elapsed_seconds.to_f / audio_duration_seconds.to_f
      histogram("ztranscribe.rtf", unit: "1", description: "ztranscribe real-time factor (elapsed / audio duration)")
        .record(rtf.round(4))
    rescue StandardError
      nil
    end

    def record_queue_snapshot(counts:)
      return unless enabled?

      depth_gauge = gauge("media_pipeline.queue.depth", unit: "1", description: "MediaAsset queue depth by status")
      counts.each do |status, count|
        depth_gauge.record(count.to_i, attributes: { "status" => status.to_s })
      end
      gauge("media_pipeline.blockages.active", unit: "1", description: "Active blocked MediaAssets")
        .record(counts["blocked"].to_i)
    rescue StandardError
      nil
    end

    def emit_log(severity:, body:, attributes: {})
      return unless enabled?
      return unless defined?(OpenTelemetry.logger_provider)

      otel_logger.on_emit(
        severity_text: severity.to_s.upcase,
        body: body.to_s,
        attributes: attributes.transform_keys(&:to_s)
      )
    rescue StandardError
      nil
    end

    private

    def enabled?
      defined?(OpenTelemetry) && !Rails.env.test?
    end

    def meter
      @meter ||= OpenTelemetry.meter_provider.meter(METER_NAME)
    end

    def otel_logger
      @otel_logger ||= OpenTelemetry.logger_provider.logger(name: LOGGER_NAME)
    end

    def counter(name, unit:, description:)
      @counters ||= {}
      @counters[name] ||= meter.create_counter(name, unit: unit, description: description)
    end

    def histogram(name, unit:, description:)
      @histograms ||= {}
      @histograms[name] ||= meter.create_histogram(name, unit: unit, description: description)
    end

    def gauge(name, unit:, description:)
      @gauges ||= {}
      @gauges[name] ||= meter.create_gauge(name, unit: unit, description: description)
    end
  end
end
