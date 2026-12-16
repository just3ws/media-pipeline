# frozen_string_literal: true

# Subscribes to Rails.error (Sentry-style error reporting hook) and:
# 1. Attaches exception details, error=true, and Panoramic View process IDs
#    to the active OpenTelemetry span (or opens a short error span) for Jaeger.
# 2. Emits a trace-correlated OTLP ERROR log record.
# 3. Persists a fingerprinted PipelineError row in PostgreSQL linked to the
#    active PanoramicRun, journey_id, correlation_id, and MediaAsset.
class ErrorTelemetrySubscriber
  SENSITIVE_KEY_PATTERN = /passw|secret|token|key|auth|cookie|session/i

  def report(error, handled:, severity:, context:, source: nil)
    return if Thread.current[:error_telemetry_active]

    Thread.current[:error_telemetry_active] = true
    ctx_hash = sanitize_context(context)
    panoramic = resolve_panoramic_context(context, ctx_hash)
    trace_meta = record_otel_error(error, handled: handled, source: source, panoramic: panoramic)

    OtelMetricsService.emit_log(
      severity: severity.to_s.upcase,
      body: "#{error.class}: #{error.message.to_s.truncate(300)}",
      attributes: {
        "exception.type" => error.class.name,
        "error.handled" => handled,
        "error.source" => source.to_s,
        "pv.run_id" => panoramic[:run_id].to_s,
        "pv.journey_id" => panoramic[:journey_id].to_s,
        "pv.point_id" => panoramic[:point_id].to_s,
        "pv.error_id" => panoramic[:error_id].to_s,
        "pv.boundary_uri" => panoramic[:boundary_uri].to_s,
        "pv.last_gate_id" => panoramic[:last_gate_id].to_s,
        "pv.last_gate_decision" => panoramic[:last_gate_decision].to_s
      }.compact_blank
    )

    PipelineError.record_occurrence!(
      error: error,
      handled: handled,
      severity: severity,
      source: source.presence || "application",
      trace_meta: trace_meta,
      panoramic: panoramic,
      context: ctx_hash
    )
    PanoramicTrailService.clear_last_error_context!
  rescue StandardError => e
    Rails.logger.warn("[ErrorTelemetrySubscriber] Failed to record error: #{e.class}: #{e.message}") if defined?(Rails)
  ensure
    Thread.current[:error_telemetry_active] = false
  end

  private

  def resolve_panoramic_context(raw_context, safe_context)
    pv = PanoramicTrailService.current_process_context
    run_id = pv[:run_id] || raw_context[:run_id] || safe_context["run_id"]
    asset_id = pv[:media_asset_id] || extract_asset_id(raw_context)

    if run_id.blank? && asset_id.present?
      asset = MediaAsset.find_by(id: asset_id)
      run_id = PanoramicTrailService.latest_run_id(asset) if asset
    end

    if run_id.present?
      if pv[:journey_id].blank? || pv[:flow_id].blank?
        run = PanoramicRun.find_by(id: run_id)
        if run
          pv[:journey_id] ||= run.journey_id
          pv[:correlation_id] ||= run.correlation_id
          pv[:flow_id] ||= run.flow_id
          pv[:media_asset_id] ||= run.media_asset_id
        end
      end
      if pv[:last_gate_id].blank?
        gate_obs = PanoramicObservation.where(panoramic_run_id: run_id)
          .where.not(gate_id: [nil, ""])
          .order(observed_at: :desc, id: :desc).first
        if gate_obs
          pv[:last_gate_id] = gate_obs.gate_id
          pv[:last_gate_decision] ||= gate_obs.decision.presence || gate_obs.outcome
        end
      end
    end

    pv.merge(run_id: run_id, media_asset_id: asset_id || pv[:media_asset_id]).compact
  end

  def extract_asset_id(raw_context)
    return nil unless raw_context.is_a?(Hash)

    direct = raw_context[:asset_id] || raw_context[:media_asset_id] || raw_context[:media_asset]&.id
    return direct.to_i if direct.present?

    job = raw_context[:job]
    arg = job.respond_to?(:arguments) ? job.arguments.first : nil
    arg.is_a?(Integer) ? arg : nil
  end

  def record_otel_error(error, handled:, source:, panoramic:)
    return {} unless defined?(OpenTelemetry)

    span = OpenTelemetry::Trace.current_span
    if span&.context&.valid?
      stamp_span_error(span, error, handled: handled, source: source, panoramic: panoramic)
      { trace_id: span.context.hex_trace_id, span_id: span.context.hex_span_id }
    else
      tracer = OpenTelemetry.tracer_provider.tracer("media-pipeline")
      captured = {}
      tracer.in_span("error.captured") do |new_span|
        stamp_span_error(new_span, error, handled: handled, source: source, panoramic: panoramic)
        captured = { trace_id: new_span.context.hex_trace_id, span_id: new_span.context.hex_span_id }
      end
      captured
    end
  end

  def stamp_span_error(span, error, handled:, source:, panoramic:)
    span.record_exception(error)
    span.status = OpenTelemetry::Trace::Status.error(error.message.to_s.truncate(200))
    attrs = {
      "error" => true,
      "exception.type" => error.class.name,
      "exception.message" => error.message.to_s.truncate(500),
      "error.handled" => ActiveModel::Type::Boolean.new.cast(handled),
      "error.source" => source.to_s
    }
    attrs["pv.run_id"] = panoramic[:run_id].to_s if panoramic[:run_id].present?
    attrs["pv.journey_id"] = panoramic[:journey_id].to_s if panoramic[:journey_id].present?
    attrs["pv.correlation_id"] = panoramic[:correlation_id].to_s if panoramic[:correlation_id].present?
    attrs["pv.flow_id"] = panoramic[:flow_id].to_s if panoramic[:flow_id].present?
    attrs["pv.point_id"] = panoramic[:point_id].to_s if panoramic[:point_id].present?
    attrs["pv.stage"] = panoramic[:stage].to_s if panoramic[:stage].present?
    attrs["pv.error_id"] = panoramic[:error_id].to_s if panoramic[:error_id].present?
    attrs["pv.ingress_id"] = (panoramic[:paired_ingress_id] || panoramic[:ingress_id]).to_s if (panoramic[:paired_ingress_id] || panoramic[:ingress_id]).present?
    attrs["pv.boundary_uri"] = panoramic[:boundary_uri].to_s if panoramic[:boundary_uri].present?
    attrs["pv.last_gate_id"] = panoramic[:last_gate_id].to_s if panoramic[:last_gate_id].present?
    attrs["pv.last_gate_decision"] = panoramic[:last_gate_decision].to_s if panoramic[:last_gate_decision].present?
    attrs["media_asset.id"] = panoramic[:media_asset_id].to_i if panoramic[:media_asset_id].present?
    span.add_attributes(attrs)
  end

  def sanitize_context(raw_context)
    return {} unless raw_context.is_a?(Hash)

    raw_context.each_with_object({}) do |(k, v), acc|
      key = k.to_s
      next if key.match?(SENSITIVE_KEY_PATTERN)
      next if %w[controller request response].include?(key)

      acc[key] = case v
      when String, Numeric, TrueClass, FalseClass, NilClass
                   v.is_a?(String) ? v.truncate(300) : v
      when ActiveJob::Base
                   { "job_class" => v.class.name, "job_id" => v.job_id, "queue" => v.queue_name }
      else
                   v.to_s.truncate(200)
      end
    end
  end
end
