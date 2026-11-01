# frozen_string_literal: true

class PanoramicTrailService
  FLOW_ID = "media-publication.v1"
  CONTRACT_VERSION = 1
  SAFE_DETAIL_KEYS = %w[
    characters component_status engine error_type profile result source_id
    vtt_present words
  ].freeze
  STAGES = [
    ["intake", "Intake"],
    ["hydration", "Hydration"],
    ["local_transcription", "Local transcription"],
    ["enrichment", "Media enrichment"],
    ["publication", "Publication"],
    ["canonical_transcription", "Canonical transcription"]
  ].freeze

  class << self
    def start!(asset:, actor_kind:, intent_id:, trigger:)
      run_id = SecureRandom.uuid
      pv = base_attributes(
        run_id: run_id,
        point_id: "intake.detected",
        stage: "intake",
        component: "media-pipeline",
        outcome: "entry"
      ).merge(
        "actor_kind" => actor_kind.to_s,
        "intent_id" => intent_id.to_s,
        "trigger" => trigger.to_s
      )
      attach_trace_context(pv, run_id)
      persist_event(asset, "panoramic_trail_started", { "pv" => pv })
      run_id
    end

    def ensure_run!(asset:, run_id: nil, trigger: "processing_resumed")
      return run_id if run_id.present?

      latest_run_id(asset) || start!(
        asset: asset,
        actor_kind: "media_pipeline",
        intent_id: "process_media_for_publication",
        trigger: trigger
      )
    end

    def latest_run_id(asset)
      event = asset.media_asset_events
        .where(event_type: "panoramic_trail_started")
        .order(created_at: :desc, id: :desc)
        .first
      event&.details&.dig("pv", "run_id")
    end

    def checkpoint!(asset:, run_id:, point_id:, stage:, component:, outcome:, details: {}, duration_ms: nil)
      pv = base_attributes(
        run_id: run_id,
        point_id: point_id,
        stage: stage,
        component: component,
        outcome: outcome
      )
      safe_details = details.to_h.stringify_keys.slice(*SAFE_DETAIL_KEYS)
      pv.merge!(safe_details) if safe_details.present?

      attach_trace_context(pv, run_id)

      if duration_ms.present?
        pv["duration_ms"] = duration_ms.to_f.round(2)
      end

      persist_event(asset, "panoramic_checkpoint", { "pv" => pv }, duration_ms: duration_ms)
    end

    def measure(asset:, run_id: nil, point_id:, stage:, component:, details: {},
      result_outcome: nil, result_details: nil, exception_outcome: "error")
      run_id = ensure_run!(asset: asset, run_id: run_id)
      started_at = monotonic_time
      checkpoint!(
        asset: asset,
        run_id: run_id,
        point_id: point_id,
        stage: stage,
        component: component,
        outcome: "entry",
        details: details
      )

      tracer = OpenTelemetry.tracer_provider.tracer("media-pipeline.panoramic")
      tracer.in_span("panoramic.#{point_id}", attributes: span_attributes(run_id, point_id, stage, component)) do |span|
        begin
          result = yield
          outcome = result_outcome ? result_outcome.call(result) : "exit"
          elapsed_ms = duration_ms_since(started_at)
          checkpoint!(
            asset: asset,
            run_id: run_id,
            point_id: point_id,
            stage: stage,
            component: component,
            outcome: outcome,
            duration_ms: elapsed_ms,
            details: details.to_h.merge(result_details ? result_details.call(result) : {})
          )
          span.set_attribute("pv.outcome", outcome.to_s)
          span.set_attribute("pv.duration_ms", elapsed_ms)
          result
        rescue StandardError => error
          elapsed_ms = duration_ms_since(started_at)
          checkpoint!(
            asset: asset,
            run_id: run_id,
            point_id: point_id,
            stage: stage,
            component: component,
            outcome: exception_outcome,
            duration_ms: elapsed_ms,
            details: details.to_h.merge("error_type" => error.class.name)
          )
          span.set_attribute("pv.outcome", exception_outcome.to_s)
          span.set_attribute("pv.error.type", error.class.name)
          span.set_attribute("pv.duration_ms", elapsed_ms)
          raise
        end
      end
    end

    private

    def base_attributes(run_id:, point_id:, stage:, component:, outcome:)
      {
        "run_id" => run_id,
        "flow_id" => FLOW_ID,
        "contract_version" => CONTRACT_VERSION,
        "point_id" => point_id,
        "stage" => stage,
        "component" => component,
        "outcome" => outcome
      }
    end

    def span_attributes(run_id, point_id, stage, component)
      {
        "pv.run_id" => run_id,
        "pv.flow_id" => FLOW_ID,
        "pv.point_id" => point_id,
        "pv.stage" => stage,
        "pv.component" => component,
        "pv.contract_version" => CONTRACT_VERSION
      }
    end

    def attach_trace_context(pv, run_id)
      span = OpenTelemetry::Trace.current_span
      return unless span&.context&.valid?

      span.set_attribute("pv.run_id", run_id)
      span.set_attribute("pv.flow_id", FLOW_ID)
      pv["trace_id"] = span.context.hex_trace_id
      pv["span_id"] = span.context.hex_span_id
    end

    def persist_event(asset, event_type, details, duration_ms: nil)
      asset.record_event!(event_type, duration_ms: duration_ms, details: details)
    rescue StandardError => error
      Rails.logger.warn("Panoramic trail event persistence failed (#{error.class}).")
      nil
    end

    def monotonic_time
      Process.clock_gettime(Process::CLOCK_MONOTONIC)
    end

    def duration_ms_since(started_at)
      ((monotonic_time - started_at) * 1000.0).round(2)
    end
  end
end
