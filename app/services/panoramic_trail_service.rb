# frozen_string_literal: true

class PanoramicTrailService
  FLOW_DEFINITION = PanoramicFlowRegistry.default
  FLOW_ID = FLOW_DEFINITION.flow_id
  CONTRACT_VERSION = FLOW_DEFINITION.contract_version
  TEST_TRACER_INTENT_ID = "public_synthetic_panoramic_tracer"
  SAFE_DETAIL_KEYS = %w[
    attempt characters component_status continued_count decision disposition
    eligible_count engine error_type handoff_latency_ms offramp_count profile queue_wait_ms
    reason_code result route_id source_id vtt_present words
    time_since_previous_ms
  ].freeze
  STAGES = FLOW_DEFINITION.stages.freeze

  class << self
    def tracer_run?(asset)
      asset.media_asset_events.where(event_type: "panoramic_trail_started")
        .order(created_at: :desc, id: :desc).first&.details&.dig("pv", "intent_id") == TEST_TRACER_INTENT_ID
    end

    def start!(asset:, actor_kind:, intent_id:, trigger:, flow_id: nil, fixture_key: nil, baseline_run_id: nil)
      run_id = SecureRandom.uuid
      correlation_id = SecureRandom.uuid
      definition = flow_id.present? ? PanoramicFlowRegistry.fetch(flow_id) : PanoramicFlowRegistry.for_target(asset.media_target)
      run_class = asset.media_target.test_only? ? "control" : "operational"
      run = nil
      PanoramicRun.transaction do
        run = PanoramicRun.create!(
          id: run_id,
          media_asset: asset,
          journey_id: asset.panoramic_journey_id,
          correlation_id: correlation_id,
          workflow_id: definition.workflow_id,
          flow_id: definition.flow_id,
          contract_version: definition.contract_version,
          run_class: run_class,
          intent_id: intent_id.to_s,
          actor_kind: actor_kind.to_s,
          trigger: trigger.to_s,
          fixture_key: fixture_key.presence || (asset.media_target.slug if run_class == "control"),
          code_revision: ENV["APP_REVISION"].presence,
          baseline_run_id: baseline_run_id,
          started_at: Time.current
        )
        pv = base_attributes(
          run_id: run_id,
          point_id: "intake.detected",
          stage: "intake",
          component: "media-pipeline",
          outcome: "entry",
          flow_definition: definition
        ).merge(
          "actor_kind" => actor_kind.to_s,
          "intent_id" => intent_id.to_s,
          "trigger" => trigger.to_s,
          "run_class" => run.run_class,
          "journey_id" => run.journey_id,
          "correlation_id" => run.correlation_id,
          "fixture_key" => run.fixture_key,
          "code_revision" => run.code_revision,
          "baseline_run_id" => run.baseline_run_id
        )
        pv.merge!(consume_job_context) if job_context_available?
        attach_trace_context(pv, run_id)
        persist_event!(asset, "panoramic_trail_started", { "pv" => pv })
      end
      run_id
    rescue StandardError => error
      Rails.logger.error("Panoramic run start evidence failed (#{error.class}).")
      nil
    end

    def ensure_run!(asset:, run_id: nil, trigger: "processing_resumed")
      return run_id if run_id.present?

      latest = PanoramicRun.where(media_asset: asset).order(started_at: :desc).first
      return latest.id if latest&.running? || latest&.held?

      start!(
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
      attempt = checkpoint_attempt(run_id, point_id, outcome)
      safe_input = details.to_h.stringify_keys.merge("attempt" => details.to_h.stringify_keys.fetch("attempt", attempt))
      safe_input.merge!(consume_job_context) if job_context_available?
      add_route_measurements!(safe_input, point_id, outcome)
      safe_input.merge!(marker_timing(run_id, outcome))
      pv = base_attributes(
        run_id: run_id,
        point_id: point_id,
        stage: stage,
        component: component,
        outcome: outcome,
        flow_definition: definition_for_run(run_id)
      )
      safe_details = safe_input.slice(*SAFE_DETAIL_KEYS)
      pv.merge!(safe_details) if safe_details.present?

      attach_trace_context(pv, run_id)

      if duration_ms.present?
        pv["duration_ms"] = duration_ms.to_f.round(2)
      end

      event = persist_event(asset, "panoramic_checkpoint", { "pv" => pv }, duration_ms: duration_ms)
      if %w[canceled interrupted duplicate].include?(outcome.to_s)
        finish_run!(run_id, outcome.to_s)
      elsif outcome.to_s == "entry"
        PanoramicRun.where(id: run_id, status: "held").update_all(status: "running", updated_at: Time.current)
      elsif point_id.to_s == "publication.complete" && outcome.to_s == "exit"
        canonical_outcome = PanoramicObservation.where(panoramic_run_id: run_id, checkpoint_id: "transcription.canonical_enqueue")
          .where.not(outcome: "entry").order(:observed_at, :id).last&.outcome
        if %w[exit skipped].include?(canonical_outcome)
          finish_run!(run_id, "completed")
        elsif canonical_outcome.present?
          finish_run!(run_id, "failed")
        end
      elsif point_id.to_s == "transcription.canonical_enqueue" && outcome.to_s == "exit"
        PanoramicRun.where(id: run_id, status: "failed").update_all(
          status: "running", completed_at: nil, path_duration_ms: nil, updated_at: Time.current
        )
      elsif %w[deferred review_required held].include?(outcome.to_s)
        PanoramicRun.where(id: run_id, status: "running").update_all(status: "held", updated_at: Time.current)
      elsif outcome.to_s == "error"
        finish_run!(run_id, "failed")
      end
      event
    end

    def with_job_context(job)
      previous = Thread.current[:panoramic_job_context]
      enqueued_at = job.respond_to?(:enqueued_at) ? job.enqueued_at : nil
      wait_ms = enqueued_at.present? ? ((Time.current - enqueued_at) * 1000).round(2) : nil
      Thread.current[:panoramic_job_context] = { "queue_wait_ms" => wait_ms, "job_id" => job.job_id, "consumed" => false }
      yield
    ensure
      Thread.current[:panoramic_job_context] = previous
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

    def base_attributes(run_id:, point_id:, stage:, component:, outcome:, flow_definition: FLOW_DEFINITION)
      run = PanoramicRun.find_by(id: run_id)
      {
        "run_id" => run_id,
        "journey_id" => run&.journey_id,
        "correlation_id" => run&.correlation_id || run_id,
        "workflow_id" => flow_definition.workflow_id,
        "flow_id" => flow_definition.flow_id,
        "contract_version" => flow_definition.contract_version,
        "point_id" => point_id,
        "stage" => stage,
        "component" => component,
        "outcome" => outcome
      }
    end

    def definition_for_run(run_id)
      flow_id = PanoramicRun.find_by(id: run_id)&.flow_id
      if flow_id.blank?
        event = MediaAssetEvent.where(event_type: "panoramic_trail_started")
          .where("details -> 'pv' ->> 'run_id' = ?", run_id.to_s).first
        flow_id = event&.details&.dig("pv", "flow_id")
      end
      flow_id.present? ? PanoramicFlowRegistry.fetch(flow_id) : FLOW_DEFINITION
    rescue PanoramicFlowRegistry::UnknownFlow
      FLOW_DEFINITION
    end

    def checkpoint_attempt(run_id, point_id, outcome)
      latest = PanoramicObservation.where(panoramic_run_id: run_id, checkpoint_id: point_id).order(:id).last
      return 1 unless latest

      outcome.to_s == "entry" || latest.outcome != "entry" ? latest.attempt + 1 : latest.attempt
    end

    def add_route_measurements!(details, point_id, outcome)
      return unless point_id.to_s.include?("gate") && outcome.to_s != "entry"

      continued = %w[released continue exit].include?(outcome.to_s)
      details["route_id"] ||= point_id.to_s
      details["decision"] ||= continued ? "continue" : "offramp"
      details["disposition"] ||= continued ? "continued" : outcome.to_s
      details["reason_code"] ||= gate_reason_code(details, outcome)
      details["eligible_count"] ||= 1
      details["continued_count"] ||= continued ? 1 : 0
      details["offramp_count"] ||= continued ? 0 : 1
    end

    def gate_reason_code(details, outcome)
      return "quota_unavailable" if details["component_status"] == "quota_gate"
      return "quota_available" if details["component_status"] == "quota_available"
      return "title_review_required" if outcome.to_s == "review_required"
      return "processing_error" if outcome.to_s == "error"
      return "validation_rejected" if outcome.to_s == "rejected"
      return "operator_hold" if outcome.to_s == "held"
      return "deferred" if outcome.to_s == "deferred"
      return "gate_released" if outcome.to_s == "released"

      "gate_#{outcome.to_s.gsub(/[^a-z0-9_]/i, "")[0, 32]}"
    end

    def marker_timing(run_id, outcome)
      previous = PanoramicObservation.where(panoramic_run_id: run_id).order(:observed_at, :id).last
      return {} unless previous

      elapsed_ms = ((Time.current - previous.observed_at) * 1000).round(2)
      values = { "time_since_previous_ms" => elapsed_ms }
      values["handoff_latency_ms"] = elapsed_ms if outcome.to_s == "entry" && previous.outcome != "entry"
      values
    end

    def finish_run!(run_id, status)
      run = PanoramicRun.find_by(id: run_id)
      return unless run

      finished_at = Time.current
      run.update!(
        status: status,
        completed_at: finished_at,
        path_duration_ms: ((finished_at - run.started_at) * 1000).round(2)
      )
    end

    def job_context_available?
      context = Thread.current[:panoramic_job_context]
      context.present? && !context["consumed"]
    end

    def consume_job_context
      context = Thread.current[:panoramic_job_context]
      return {} unless context.present? && !context["consumed"]

      context["consumed"] = true
      context.slice("queue_wait_ms", "job_id")
    end

    def span_attributes(run_id, point_id, stage, component)
      definition = definition_for_run(run_id)
      run = PanoramicRun.find_by(id: run_id)
      {
        "pv.run_id" => run_id,
        "pv.journey_id" => run&.journey_id,
        "pv.correlation_id" => run&.correlation_id || run_id,
        "pv.workflow_id" => definition.workflow_id,
        "pv.flow_id" => definition.flow_id,
        "pv.point_id" => point_id,
        "pv.stage" => stage,
        "pv.component" => component,
        "pv.contract_version" => definition.contract_version
      }
    end

    def attach_trace_context(pv, run_id)
      span = OpenTelemetry::Trace.current_span
      return unless span&.context&.valid?

      definition = definition_for_run(run_id)
      span.set_attribute("pv.run_id", run_id)
      span.set_attribute("pv.workflow_id", definition.workflow_id)
      span.set_attribute("pv.flow_id", definition.flow_id)
      pv["trace_id"] = span.context.hex_trace_id
      pv["span_id"] = span.context.hex_span_id
    end

    def persist_event(asset, event_type, details, duration_ms: nil)
      PanoramicRun.transaction { persist_event!(asset, event_type, details, duration_ms: duration_ms) }
    rescue StandardError => error
      Rails.logger.error("Panoramic trail evidence persistence failed (#{error.class}).")
      nil
    end

    def persist_event!(asset, event_type, details, duration_ms: nil)
      event = asset.record_event!(event_type, duration_ms: duration_ms, details: details)
      persist_observation(event) if %w[panoramic_checkpoint panoramic_trail_started].include?(event_type)
      event
    end

    def persist_observation(event)
      pv = event.details.to_h.fetch("pv", {})
      run = PanoramicRun.find_by(id: pv["run_id"])
      return unless run

      PanoramicObservation.create!(
        panoramic_run: run,
        media_asset_event: event,
        journey_id: run.journey_id,
        correlation_id: run.correlation_id,
        checkpoint_id: pv.fetch("point_id"),
        stage: pv.fetch("stage"),
        component: pv.fetch("component"),
        route_id: pv["route_id"],
        decision: pv["decision"],
        reason_code: pv["reason_code"],
        disposition: pv["disposition"],
        eligible_count: pv["eligible_count"],
        continued_count: pv["continued_count"],
        offramp_count: pv["offramp_count"],
        outcome: pv.fetch("outcome"),
        attempt: pv.fetch("attempt", 1),
        duration_ms: pv["duration_ms"],
        queue_wait_ms: pv["queue_wait_ms"],
        time_since_previous_ms: pv["time_since_previous_ms"],
        handoff_latency_ms: pv["handoff_latency_ms"],
        observed_at: event.created_at
      )
    end

    def monotonic_time
      Process.clock_gettime(Process::CLOCK_MONOTONIC)
    end

    def duration_ms_since(started_at)
      ((monotonic_time - started_at) * 1000.0).round(2)
    end
  end
end
