# frozen_string_literal: true

require "open3"
require "uri"

class PanoramicTrailService
  class EvidencePersistenceError < StandardError; end

  FLOW_DEFINITION = PanoramicFlowRegistry.default
  FLOW_ID = FLOW_DEFINITION.flow_id
  CONTRACT_VERSION = FLOW_DEFINITION.contract_version
  TEST_TRACER_INTENT_ID = "public_synthetic_panoramic_tracer"
  MAX_GATE_CONTEXT_EVENTS = 32
  SAFE_BOUNDARY_SCHEMES = %w[
    maildir http graphql mcp cli solid_queue youtube git subprocess pg cron storage
  ].freeze
  UNSAFE_URI_PATTERN = %r{/(?:Users|private|var|tmp|Volumes)/|\.(?:mp4|mov|m4v|mkv|wav|avi|mp3|flac)\b}i
  SAFE_DETAIL_KEYS = %w[
    attempt boundary_role boundary_uri causation_id characters child_run_id
    component_status continued_count decision disposition eligible_count engine
    error_id error_type egress_id gate_id handoff_latency_ms ingress_id
    observation_uuid offramp_count paired_ingress_id parent_run_id profile
    queue_wait_ms reason_code result route_id source_id time_since_previous_ms
    vtt_present words confidence_source confidence_threshold high_confidence_count
    medium_confidence_count low_confidence_count automatic_candidate_count
    unresolved_candidate_count token_timing_count estimated_timing_count
    operator_bleep_count operator_keep_count bytes_confirmed total_bytes progress_percent
  ].freeze
  STAGES = FLOW_DEFINITION.stages.freeze

  class << self
    def current_code_revision
      env_rev = ENV["APP_REVISION"].presence
      return env_rev if env_rev

      @current_code_revision ||= begin
        out, _err, status = Open3.capture3("git", "-C", Rails.root.to_s, "rev-parse", "HEAD")
        rev = status.success? ? out.to_s.strip : ""
        rev.match?(/\A[0-9a-f]{7,40}\z/) ? rev : nil
      rescue StandardError
        nil
      end
    end

    def tracer_run?(asset)
      return false unless asset

      asset.media_asset_events.where(event_type: "panoramic_trail_started")
        .order(created_at: :desc, id: :desc).first&.details&.dig("pv", "intent_id") == TEST_TRACER_INTENT_ID
    end

    def sanitize_boundary_uri(raw_uri)
      return nil if raw_uri.blank?

      candidate = raw_uri.to_s.strip.split(/[?#]/, 2).first.to_s
      scheme, rest = candidate.split("://", 2)
      return nil unless SAFE_BOUNDARY_SCHEMES.include?(scheme) && rest.present?
      return nil if candidate.match?(UNSAFE_URI_PATTERN)
      if rest.split("/", 2).first.include?("@")
        return nil unless scheme == "http"

        parsed = URI.parse(candidate)
        return nil unless parsed.is_a?(URI::HTTP) && parsed.host.present?

        parsed.user = nil
        parsed.password = nil
        candidate = parsed.to_s
        scheme, rest = candidate.split("://", 2)
      end
      return nil unless rest.match?(/\A[A-Za-z0-9._:\/@-]{1,200}\z/)

      "#{scheme}://#{rest}"
    rescue URI::InvalidURIError
      nil
    end

    def start!(asset: nil, actor_kind:, intent_id:, trigger:, flow_id: nil, fixture_key: nil,
      baseline_run_id: nil, point_id: "intake.detected", stage: "intake", component: "media-pipeline",
      boundary_uri: nil, parent_run_id: nil, parent_checkpoint_id: nil, causation_id: nil,
      journey_id: nil, run_class: nil)
      run_id = SecureRandom.uuid
      correlation_id = SecureRandom.uuid
      ingress_id = SecureRandom.uuid
      definition = resolve_start_definition(flow_id, asset)
      resolved_class = run_class.presence || (asset&.media_target&.test_only? ? "control" : "operational")
      parent_run = parent_run_id.present? ? PanoramicRun.find_by(id: parent_run_id) : nil
      resolved_journey = journey_id.presence || asset&.panoramic_journey_id || parent_run&.journey_id || SecureRandom.uuid
      resolved_cause = causation_id.presence || current_causation_id
      safe_uri = sanitize_boundary_uri(boundary_uri) || default_boundary_uri_for(point_id, "entry", asset)
      pillar = defined?(PanoramicFlowPillar) ? PanoramicFlowPillar.current_pillar : {}
      surface_flow_id = catalog_flow_id(definition.flow_id) || catalog_flow_id(flow_id) || pillar["flow_id"]

      PanoramicRun.transaction do
        run = PanoramicRun.create!(
          id: run_id,
          media_asset: asset,
          journey_id: resolved_journey,
          correlation_id: correlation_id,
          workflow_id: definition.workflow_id,
          flow_id: definition.flow_id,
          surface_flow_id: surface_flow_id,
          contract_version: definition.contract_version,
          run_class: resolved_class,
          intent_id: intent_id.to_s,
          actor_kind: actor_kind.to_s,
          trigger: trigger.to_s,
          fixture_key: fixture_key.presence || (asset&.media_target&.slug if resolved_class == "control"),
          code_revision: current_code_revision,
          baseline_run_id: baseline_run_id,
          parent_run_id: parent_run&.id,
          parent_checkpoint_id: parent_checkpoint_id,
          ingress_id: ingress_id,
          causation_id: resolved_cause,
          ingress_boundary_uri: safe_uri,
          started_at: Time.current
        )
        pv = build_start_pv(
          run: run, definition: definition, point_id: point_id, stage: stage,
          component: component, ingress_id: ingress_id, causation_id: resolved_cause,
          boundary_uri: safe_uri, surface_flow_id: surface_flow_id, surface: pillar["surface"]
        )
        with_active_or_root_span("panoramic.#{point_id}", run_id: run_id) do |span|
          attach_trace_context(pv, run_id)
          stamp_boundary_span_attributes(span, pv)
        end
        if asset
          persist_event!(asset, "panoramic_trail_started", { "pv" => pv })
        else
          persist_standalone_observation!(run, pv)
        end
        Thread.current[:panoramic_process_context] = {
          run_id: run_id,
          journey_id: run.journey_id,
          correlation_id: run.correlation_id,
          flow_id: run.flow_id,
          point_id: point_id,
          stage: stage,
          media_asset_id: asset&.id,
          ingress_id: ingress_id,
          causation_id: resolved_cause,
          boundary_uri: safe_uri
        }.compact
      end
      run_id
    rescue StandardError => error
      Rails.logger.error("Panoramic run start evidence failed (#{error.class}).")
      raise EvidencePersistenceError, "Panoramic run start evidence could not be persisted", cause: error
    end

    def ensure_run!(asset:, run_id: nil, trigger: "processing_resumed", point_id: "intake.detected",
      stage: "intake", boundary_uri: nil)
      return run_id if run_id.present?

      envelope_run_id = current_job_envelope["run_id"]
      if envelope_run_id.present?
        enveloped = PanoramicRun.find_by(id: envelope_run_id, media_asset_id: asset.id, parent_run_id: nil)
        return enveloped.id if enveloped && (enveloped.running? || enveloped.held?)
      end

      latest = PanoramicRun.where(media_asset: asset, parent_run_id: nil).order(started_at: :desc).first
      return latest.id if latest&.running? || latest&.held?

      start!(
        asset: asset,
        actor_kind: "media_pipeline",
        intent_id: "process_media_for_publication",
        trigger: trigger,
        point_id: point_id,
        stage: stage,
        boundary_uri: boundary_uri
      )
    end

    def latest_run_id(asset)
      return nil unless asset

      parent_run = PanoramicRun.where(media_asset: asset, parent_run_id: nil).order(started_at: :desc).first
      return parent_run.id if parent_run

      event = asset.media_asset_events
        .where(event_type: "panoramic_trail_started")
        .order(created_at: :desc, id: :desc)
        .first
      event&.details&.dig("pv", "run_id")
    end

    def checkpoint!(asset: nil, run_id:, point_id:, stage:, component:, outcome:, details: {},
      duration_ms: nil, observation_uuid: nil, boundary_role: nil, paired_ingress_id: nil,
      causation_id: nil, boundary_uri: nil, code_location_override: nil)
      obs_uuid = observation_uuid.presence || SecureRandom.uuid
      attempt = checkpoint_attempt(run_id, point_id, outcome)
      safe_input = details.to_h.stringify_keys.merge("attempt" => details.to_h.stringify_keys.fetch("attempt", attempt))
      safe_input.merge!(consume_job_context) if job_context_available?
      add_route_measurements!(safe_input, point_id, outcome, run_id)
      safe_input.merge!(marker_timing(run_id, outcome))

      role = resolve_boundary_role(boundary_role || safe_input["boundary_role"], point_id, outcome, run_id)
      paired_id = resolve_paired_ingress_id(run_id, point_id, role, paired_ingress_id || safe_input["paired_ingress_id"])
      cause_id = causation_id.presence || safe_input["causation_id"].presence || (role == "ingress" ? current_causation_id : nil)
      safe_uri = sanitize_boundary_uri(boundary_uri || safe_input["boundary_uri"]) ||
        default_boundary_uri_for(point_id, outcome, asset)

      pv = base_attributes(
        run_id: run_id, point_id: point_id, stage: stage, component: component,
        outcome: outcome, flow_definition: definition_for_run(run_id)
      )
      pillar = defined?(PanoramicFlowPillar) ? PanoramicFlowPillar.current_pillar : {}
      pv["surface_flow_id"] = pillar["flow_id"].presence || PanoramicRun.find_by(id: run_id)&.surface_flow_id
      pv["surface"] = pillar["surface"]
      safe_details = safe_input.slice(*SAFE_DETAIL_KEYS)
      pv.merge!(safe_details) if safe_details.present?
      apply_boundary_identity!(pv, obs_uuid: obs_uuid, role: role, paired_id: paired_id, cause_id: cause_id, safe_uri: safe_uri)
      pv["workflow_context"] = workflow_context_for(
        run_id: run_id, point_id: point_id, stage: stage, component: component,
        outcome: outcome, details: safe_input
      )
      pv["gate_id"] = gate_identifier_for(point_id, run_id: run_id) if gate_checkpoint?(point_id, run_id: run_id)
      pv["code_location"] = code_location_override.presence ||
        safe_input.delete("__code_location").presence || instrumentation_location
      pv["duration_ms"] = duration_ms.to_f.round(2) if duration_ms.present?

      attach_checkpoint_trace!(pv, run_id, point_id, stage, component, outcome)
      event = persist_checkpoint_record(asset, run_id, pv, duration_ms: duration_ms)
      update_process_context_after_checkpoint!(pv, asset, safe_input, outcome)
      transition_run_after_checkpoint!(run_id, point_id, outcome, obs_uuid, safe_uri)
      event
    end

    def record_effector!(boundary_uri: nil, location: nil)
      stack = Thread.current[:panoramic_effector_stack]
      return unless stack.is_a?(Array) && stack.any?

      frame = stack.last
      frame[:boundary_uri] = sanitize_boundary_uri(boundary_uri) if boundary_uri.present?
      frame[:location] = location.presence || instrumentation_location
    end

    def with_job_context(job)
      previous = Thread.current[:panoramic_job_context]
      previous_process = Thread.current[:panoramic_process_context]
      previous_envelope = Thread.current[:panoramic_job_envelope]
      Thread.current[:panoramic_last_error_context] = nil
      enqueued_at = job.respond_to?(:enqueued_at) ? job.enqueued_at : nil
      wait_ms = enqueued_at.present? ? ((Time.current - enqueued_at) * 1000).round(2) : nil
      envelope = job.respond_to?(:panoramic_envelope) ? job.panoramic_envelope.to_h.stringify_keys : {}
      Thread.current[:panoramic_job_envelope] = envelope
      Thread.current[:panoramic_job_context] = {
        "queue_wait_ms" => wait_ms,
        "job_id" => job.job_id,
        "causation_id" => envelope["causation_id"],
        "consumed" => false
      }.compact
      if envelope.any?
        set_process_context(
          run_id: envelope["run_id"],
          journey_id: envelope["journey_id"],
          correlation_id: envelope["correlation_id"],
          flow_id: envelope["flow_id"],
          causation_id: envelope["causation_id"],
          media_asset_id: envelope["media_asset_id"]
        )
      end
      yield
    rescue StandardError
      Thread.current[:panoramic_last_error_context] = Thread.current[:panoramic_process_context]&.dup
      raise
    ensure
      Thread.current[:panoramic_job_context] = previous
      Thread.current[:panoramic_process_context] = previous_process
      Thread.current[:panoramic_job_envelope] = previous_envelope
    end

    def current_process_context
      active = Thread.current[:panoramic_process_context]
      return active.dup if active.present?

      Thread.current[:panoramic_last_error_context]&.dup || {}
    end

    def clear_last_error_context!
      Thread.current[:panoramic_last_error_context] = nil
    end

    def set_process_context(attrs)
      current = Thread.current[:panoramic_process_context] || {}
      Thread.current[:panoramic_process_context] = current.merge(attrs.compact)
    end

    def current_handoff_envelope
      ctx = current_process_context
      pillar = defined?(PanoramicFlowPillar) ? PanoramicFlowPillar.current_pillar : {}
      causation = ctx[:last_egress_id] || ctx[:ingress_id] || pillar["pillar_ingress_id"] || ctx[:causation_id]
      meta = trace_metadata(run_id: ctx[:run_id])
      {
        "run_id" => ctx[:run_id],
        "journey_id" => ctx[:journey_id],
        "correlation_id" => ctx[:correlation_id],
        "flow_id" => ctx[:flow_id],
        "causation_id" => causation,
        "media_asset_id" => ctx[:media_asset_id],
        "trace_id" => meta[:trace_id],
        "parent_span_id" => meta[:parent_span_id]
      }.compact
    end

    def measure(asset:, run_id: nil, point_id:, stage:, component:, details: {},
      result_outcome: nil, result_details: nil, exception_outcome: "error",
      ingress_boundary_uri: nil, egress_boundary_uri: nil, error_boundary_uri: nil)
      run_id = ensure_run!(asset: asset, run_id: run_id)
      started_at = monotonic_time
      entry_uuid = SecureRandom.uuid
      caller_loc = instrumentation_location

      with_run_span(run_id, "panoramic.#{point_id}", attributes: span_attributes(run_id, point_id, stage, component)) do |span|
        with_measure_frame do |effector_frame|
          checkpoint!(
            asset: asset, run_id: run_id, point_id: point_id, stage: stage,
            component: component, outcome: "entry", details: details,
            observation_uuid: entry_uuid, boundary_role: "ingress",
            boundary_uri: ingress_boundary_uri, code_location_override: caller_loc
          )
          begin
            result = yield
            outcome = result_outcome ? result_outcome.call(result) : "exit"
            elapsed_ms = duration_ms_since(started_at)
            resolved_egress_uri = resolve_dynamic_uri(egress_boundary_uri, result) || effector_frame[:boundary_uri]
            egress_uuid = SecureRandom.uuid
            checkpoint!(
              asset: asset, run_id: run_id, point_id: point_id, stage: stage,
              component: component, outcome: outcome, duration_ms: elapsed_ms,
              observation_uuid: egress_uuid, paired_ingress_id: entry_uuid,
              boundary_uri: resolved_egress_uri,
              code_location_override: effector_frame[:location] || caller_loc,
              details: details.to_h.merge(result_details ? result_details.call(result) : {})
            )
            span.set_attribute("pv.outcome", outcome.to_s)
            span.set_attribute("pv.duration_ms", elapsed_ms)
            span.set_attribute("pv.ingress_id", entry_uuid)
            span.set_attribute("pv.egress_id", egress_uuid)
            result
          rescue StandardError => error
            elapsed_ms = duration_ms_since(started_at)
            resolved_err_outcome = exception_outcome.respond_to?(:call) ? exception_outcome.call(error) : exception_outcome
            resolved_err_uri = resolve_dynamic_uri(error_boundary_uri, error) || effector_frame[:boundary_uri]
            err_uuid = SecureRandom.uuid
            checkpoint!(
              asset: asset, run_id: run_id, point_id: point_id, stage: stage,
              component: component, outcome: resolved_err_outcome, duration_ms: elapsed_ms,
              observation_uuid: err_uuid, paired_ingress_id: entry_uuid,
              boundary_uri: resolved_err_uri,
              code_location_override: exception_location(error).presence || effector_frame[:location] || caller_loc,
              details: details.to_h.merge("error_type" => error.class.name)
            )
            span.set_attribute("pv.outcome", resolved_err_outcome.to_s)
            span.set_attribute("pv.error.type", error.class.name)
            span.set_attribute("pv.error_id", err_uuid)
            span.set_attribute("pv.ingress_id", entry_uuid)
            span.set_attribute("pv.duration_ms", elapsed_ms)
            raise
          end
        end
      end
    end

    def run_subprocess!(parent_run_id:, parent_checkpoint_id:, asset: nil, flow_id: "ztranscribe.v1",
      intent_id:, trigger:, entry_point_id:, entry_stage:, exit_point_id:, exit_stage:,
      error_point_id:, component: "ztranscribe", ingress_boundary_uri:, egress_boundary_uri:,
      error_boundary_uri:, success_predicate: nil)
      PanoramicFlowPillar.with_pillar(
        surface: "subprocess",
        boundary_uri: ingress_boundary_uri,
        flow_id: flow_id,
        actor_kind: "subprocess",
        trigger: trigger,
        run_id: parent_run_id,
        success_predicate: lambda { |pair|
          subprocess_result = pair.is_a?(Array) ? pair.first : pair
          success_predicate ? success_predicate.call(subprocess_result) : true
        }
      ) do
        run_subprocess_with_pillar!(
          parent_run_id: parent_run_id, parent_checkpoint_id: parent_checkpoint_id,
          asset: asset, flow_id: flow_id, intent_id: intent_id, trigger: trigger,
          entry_point_id: entry_point_id, entry_stage: entry_stage, exit_point_id: exit_point_id,
          exit_stage: exit_stage, error_point_id: error_point_id, component: component,
          ingress_boundary_uri: ingress_boundary_uri, egress_boundary_uri: egress_boundary_uri,
          error_boundary_uri: error_boundary_uri, success_predicate: success_predicate
        ) { |child_run_id| yield child_run_id }
      end
    end

    def run_subprocess_with_pillar!(parent_run_id:, parent_checkpoint_id:, asset: nil, flow_id: "ztranscribe.v1",
      intent_id:, trigger:, entry_point_id:, entry_stage:, exit_point_id:, exit_stage:,
      error_point_id:, component: "ztranscribe", ingress_boundary_uri:, egress_boundary_uri:,
      error_boundary_uri:, success_predicate: nil)
      parent_run = parent_run_id.present? ? PanoramicRun.find_by(id: parent_run_id) : nil
      saved_ctx = Thread.current[:panoramic_process_context]&.dup
      child_run_id = start!(
        asset: nil,
        actor_kind: "subprocess",
        intent_id: intent_id,
        trigger: trigger,
        flow_id: flow_id,
        parent_run_id: parent_run&.id,
        parent_checkpoint_id: parent_checkpoint_id,
        journey_id: parent_run&.journey_id || asset&.panoramic_journey_id,
        run_class: parent_run&.run_class,
        point_id: entry_point_id,
        stage: entry_stage,
        component: component,
        boundary_uri: ingress_boundary_uri
      )
      child_run = child_run_id ? PanoramicRun.find_by(id: child_run_id) : nil
      child_run&.update_column(:media_asset_id, asset.id) if asset && child_run
      child_ingress_id = child_run&.ingress_id
      started_at = monotonic_time

      begin
        result = yield(child_run_id)
        elapsed_ms = duration_ms_since(started_at)
        succeeded = success_predicate ? success_predicate.call(result) : true
        if child_run_id
          if succeeded
            egress_id = SecureRandom.uuid
            checkpoint!(
              asset: nil, run_id: child_run_id, point_id: exit_point_id, stage: exit_stage,
              component: component, outcome: "exit", duration_ms: elapsed_ms,
              observation_uuid: egress_id, boundary_role: "egress",
              paired_ingress_id: child_ingress_id, boundary_uri: egress_boundary_uri,
              details: { "component_status" => result.is_a?(Symbol) ? result.to_s : "completed" }
            )
            finish_run!(child_run_id, "completed", terminal_id: egress_id, terminal_uri: egress_boundary_uri)
          else
            error_id = SecureRandom.uuid
            checkpoint!(
              asset: nil, run_id: child_run_id, point_id: error_point_id, stage: entry_stage,
              component: component, outcome: "error", duration_ms: elapsed_ms,
              observation_uuid: error_id, boundary_role: "error",
              paired_ingress_id: child_ingress_id, boundary_uri: error_boundary_uri,
              details: { "reason_code" => result.to_s, "component_status" => result.to_s }
            )
            finish_run!(child_run_id, "failed", terminal_id: error_id, terminal_uri: error_boundary_uri)
          end
        end
        [result, child_run_id]
      rescue StandardError => error
        if child_run_id
          elapsed_ms = duration_ms_since(started_at)
          error_id = SecureRandom.uuid
          checkpoint!(
            asset: nil, run_id: child_run_id, point_id: error_point_id, stage: entry_stage,
            component: component, outcome: "error", duration_ms: elapsed_ms,
            observation_uuid: error_id, boundary_role: "error",
            paired_ingress_id: child_ingress_id, boundary_uri: error_boundary_uri,
            code_location_override: exception_location(error),
            details: { "error_type" => error.class.name }
          )
          finish_run!(child_run_id, "failed", terminal_id: error_id, terminal_uri: error_boundary_uri)
        end
        raise
      ensure
        Thread.current[:panoramic_process_context] = saved_ctx if saved_ctx
      end
    end

    def with_run_span(run_id, span_name, tracer_name: "media-pipeline.panoramic", attributes: {})
      tracer = OpenTelemetry.tracer_provider.tracer(tracer_name)
      origin = run_trace_context(run_id)
      current_span = OpenTelemetry::Trace.current_span

      if current_span&.context&.valid? && (origin[:trace_id].blank? || current_span.context.hex_trace_id == origin[:trace_id])
        return tracer.in_span(span_name, attributes: attributes.compact) { |span| yield span }
      end

      if origin[:trace_id].present? && origin[:span_id].present?
        traceparent = "00-#{origin[:trace_id]}-#{origin[:span_id]}-01"
        parent_ctx = OpenTelemetry.propagation.extract({ "traceparent" => traceparent })
        links = current_span&.context&.valid? ? [OpenTelemetry::Trace::Link.new(current_span.context)] : nil
        return OpenTelemetry::Context.with_current(parent_ctx) do
          tracer.in_span(span_name, attributes: attributes.compact, links: links) { |span| yield span }
        end
      end

      tracer.in_span(span_name, attributes: attributes.compact) { |span| yield span }
    end

    def run_trace_context(run_id)
      return {} if run_id.blank?

      obs = PanoramicObservation.where(panoramic_run_id: run_id).order(:observed_at, :id).first
      if obs && obs.trace_id.present? && obs.span_id.present?
        return { trace_id: obs.trace_id, span_id: obs.span_id }
      end

      event = MediaAssetEvent.where(event_type: "panoramic_trail_started")
        .where("details -> 'pv' ->> 'run_id' = ?", run_id.to_s)
        .order(:created_at, :id).first
      trace_id = event&.details&.dig("pv", "trace_id")
      span_id = event&.details&.dig("pv", "span_id")

      if trace_id.blank? || span_id.blank?
        obs_pv = obs&.media_asset_event&.details&.dig("pv").to_h
        trace_id ||= obs_pv["trace_id"]
        span_id ||= obs_pv["span_id"]
      end

      return {} if trace_id.blank? || span_id.blank?

      { trace_id: trace_id, span_id: span_id }
    end

    def trace_metadata(run_id: nil)
      span = OpenTelemetry::Trace.current_span
      origin = run_trace_context(run_id)
      if span&.context&.valid?
        trace_id = origin[:trace_id].presence || span.context.hex_trace_id
        span_id = span.context.hex_span_id
        {
          traceparent: "00-#{trace_id}-#{span_id}-01",
          trace_id: trace_id,
          parent_span_id: span_id
        }
      elsif origin[:trace_id].present? && origin[:span_id].present?
        {
          traceparent: "00-#{origin[:trace_id]}-#{origin[:span_id]}-01",
          trace_id: origin[:trace_id],
          parent_span_id: origin[:span_id]
        }
      else
        {}
      end
    end

    def subprocess_otel_env(run_id: nil)
      meta = trace_metadata(run_id: run_id)
      return {} if meta.empty?

      {
        "TRACEPARENT" => meta[:traceparent],
        "ZDOTS_TRACE_ID" => meta[:trace_id],
        "ZDOTS_PARENT_SPAN_ID" => meta[:parent_span_id],
        "ZDOTS_SPAN_ID" => meta[:parent_span_id],
        "ZDOTS_OTLP_ENDPOINT" => PipelineConfigService.otel_endpoint
      }
    end

    private

    def resolve_start_definition(flow_id, asset)
      if flow_id.present?
        PanoramicFlowRegistry.fetch(flow_id)
      elsif asset&.media_target
        PanoramicFlowRegistry.for_target(asset.media_target)
      else
        FLOW_DEFINITION
      end
    end

    def catalog_flow_id(candidate)
      return if candidate.blank?

      PanoramicFlowPillar::FLOW_CATALOG.find { |flow| flow[:flow_id] == candidate.to_s }&.fetch(:flow_id)
    end

    def build_start_pv(run:, definition:, point_id:, stage:, component:, ingress_id:, causation_id:, boundary_uri:,
      surface_flow_id:, surface:)
      pv = base_attributes(
        run_id: run.id, point_id: point_id, stage: stage, component: component,
        outcome: "entry", flow_definition: definition
      ).merge(
        "observation_uuid" => ingress_id,
        "boundary_role" => "ingress",
        "ingress_id" => ingress_id,
        "causation_id" => causation_id,
        "boundary_uri" => boundary_uri,
        "surface_flow_id" => surface_flow_id,
        "surface" => surface,
        "parent_run_id" => run.parent_run_id,
        "actor_kind" => run.actor_kind,
        "intent_id" => run.intent_id,
        "trigger" => run.trigger,
        "run_class" => run.run_class,
        "journey_id" => run.journey_id,
        "correlation_id" => run.correlation_id,
        "fixture_key" => run.fixture_key,
        "code_revision" => run.code_revision,
        "baseline_run_id" => run.baseline_run_id
      ).compact
      loc = instrumentation_location
      origin = origin_context(run).merge("code_location" => loc, "ingress_id" => ingress_id,
        "boundary_uri" => boundary_uri, "surface_flow_id" => surface_flow_id, "surface" => surface).compact
      pv["workflow_context"] = { "origin" => origin, "previous_checkpoint" => nil, "gate_history" => [] }
      pv["code_location"] = loc
      pv.merge!(consume_job_context) if job_context_available?
      pv
    end

    def current_job_envelope
      Thread.current[:panoramic_job_envelope] || {}
    end

    def current_causation_id
      env_cause = current_job_envelope["causation_id"]
      return env_cause if env_cause.present?

      ctx = Thread.current[:panoramic_process_context] || {}
      return ctx[:last_egress_id] if ctx[:last_egress_id].present?

      pillar = defined?(PanoramicFlowPillar) ? PanoramicFlowPillar.current_pillar : {}
      pillar["pillar_ingress_id"]
    end

    def resolve_boundary_role(explicit_role, point_id, outcome, run_id)
      if explicit_role.present? && PanoramicObservation::BOUNDARY_ROLES.include?(explicit_role.to_s)
        return explicit_role.to_s
      end
      return "ingress" if outcome.to_s == "entry"
      return "handoff" if point_id.to_s.include?("handoff")
      return "error" if %w[error failed quarantined].include?(outcome.to_s)
      return "gate" if gate_checkpoint?(point_id, run_id: run_id)
      return "egress" if %w[exit completed canceled duplicate interrupted].include?(outcome.to_s)

      "checkpoint"
    end

    def resolve_paired_ingress_id(run_id, point_id, role, explicit_paired_id)
      return explicit_paired_id if explicit_paired_id.present?
      return nil unless %w[egress error handoff].include?(role) && run_id.present?

      candidates = [point_id.to_s]
      candidates << "publication.execute" if point_id.to_s == "publication.complete"
      matched = PanoramicObservation.where(panoramic_run_id: run_id, checkpoint_id: candidates, boundary_role: "ingress")
        .order(observed_at: :desc, id: :desc).pick(:observation_uuid)
      return matched if matched.present?

      PanoramicRun.where(id: run_id).pick(:ingress_id)
    end

    def default_boundary_uri_for(point_id, outcome, asset)
      slug = asset&.media_target&.slug || "global"
      case [point_id.to_s, outcome.to_s]
      when ["intake.detected", "entry"] then "maildir://#{slug}/pending"
      when ["intake.detected", "error"] then "maildir://#{slug}/corrupt"
      when ["intake.handoff_to_hydration", "exit"] then "solid_queue://media_hydrate/HydrateMediaAssetJob"
      when ["hydration.materialize_and_validate", "entry"] then "maildir://#{slug}/hydrating"
      when ["hydration.materialize_and_validate", "exit"] then "maildir://#{slug}/pending"
      when ["hydration.materialize_and_validate", "error"] then "maildir://#{slug}/failed/.error.log"
      when ["intake.content_identity", "duplicate"] then "maildir://#{slug}/duplicates"
      when ["transcription.audio.extract", "entry"], ["transcription.audio.extract", "exit"]
        "subprocess://ffmpeg/audio_16k_pcm"
      when ["transcription.local.ztranscribe", "entry"], ["transcription.local.ztranscribe", "exit"]
        "subprocess://ztranscribe/path_a_wav"
      when ["enrichment.process", "entry"] then "maildir://#{slug}/processing"
      when ["enrichment.process", "exit"] then "maildir://#{slug}/enriched"
      when ["enrichment.process", "error"] then "maildir://#{slug}/failed/.error.log"
      when ["publication.round_robin_gate", "released"], ["publication.round_robin_gate", "exit"]
        "solid_queue://media_publish/PublishMediaAssetJob"
      when ["publication.quota_gate", "deferred"], ["publication.quota_gate", "released"]
        "youtube://quota_ledger"
      when ["publication.execute", "entry"] then "maildir://#{slug}/enriched"
      when ["publication.execute", "error"] then "maildir://#{slug}/failed/.error.log"
      when ["publication.complete", "exit"] then "maildir://#{slug}/processed"
      when ["transcription.canonical_enqueue", "entry"], ["transcription.canonical_enqueue", "exit"]
        "subprocess://ztranscribe/path_b_canonical"
      when ["post_publish.patreon", "exit"], ["post_publish.complete", "exit"]
        "storage://patreon/posts"
      when ["lifecycle.operator_cancel", "canceled"] then "maildir://#{slug}/canceled"
      else nil
      end
    end

    def apply_boundary_identity!(pv, obs_uuid:, role:, paired_id:, cause_id:, safe_uri:)
      pv["observation_uuid"] = obs_uuid
      pv["boundary_role"] = role
      pv["ingress_id"] = obs_uuid if role == "ingress"
      if %w[egress handoff].include?(role)
        pv["egress_id"] = obs_uuid
        pv["paired_ingress_id"] = paired_id if paired_id.present?
      elsif role == "error"
        pv["error_id"] = obs_uuid
        pv["paired_ingress_id"] = paired_id if paired_id.present?
      end
      pv["causation_id"] = cause_id if cause_id.present?
      pv["boundary_uri"] = safe_uri if safe_uri.present?
    end

    def attach_checkpoint_trace!(pv, run_id, point_id, stage, component, outcome)
      if Thread.current[:panoramic_in_measure_span]
        attach_trace_context(pv, run_id)
        stamp_boundary_span_attributes(OpenTelemetry::Trace.current_span, pv)
      else
        attrs = span_attributes(run_id, point_id, stage, component).merge("pv.outcome" => outcome.to_s)
        with_run_span(run_id, "panoramic.#{point_id}.#{outcome}", attributes: attrs) do |span|
          attach_trace_context(pv, run_id)
          stamp_boundary_span_attributes(span, pv)
        end
      end
    end

    def stamp_boundary_span_attributes(span, pv)
      return unless span&.context&.valid?

      attrs = {
        "pv.observation_id" => pv["observation_uuid"],
        "pv.boundary_role" => pv["boundary_role"],
        "pv.ingress_id" => pv["ingress_id"] || pv["paired_ingress_id"],
        "pv.egress_id" => pv["egress_id"],
        "pv.error_id" => pv["error_id"],
        "pv.causation_id" => pv["causation_id"],
        "pv.boundary_uri" => pv["boundary_uri"]
      }.compact
      span.add_attributes(attrs) if attrs.any?
    end

    def with_measure_frame
      prev_in_measure = Thread.current[:panoramic_in_measure_span]
      stack = (Thread.current[:panoramic_effector_stack] ||= [])
      frame = { boundary_uri: nil, location: nil }
      stack.push(frame)
      Thread.current[:panoramic_in_measure_span] = true
      yield frame
    ensure
      stack.pop
      Thread.current[:panoramic_in_measure_span] = prev_in_measure
    end

    def resolve_dynamic_uri(uri_or_proc, value)
      raw = uri_or_proc.respond_to?(:call) ? uri_or_proc.call(value) : uri_or_proc
      sanitize_boundary_uri(raw)
    end

    def persist_checkpoint_record(asset, run_id, pv, duration_ms: nil)
      if asset
        persist_event(asset, "panoramic_checkpoint", { "pv" => pv }, duration_ms: duration_ms)
      else
        run = PanoramicRun.find_by(id: run_id)
        raise EvidencePersistenceError, "Panoramic run #{run_id} is unavailable for checkpoint evidence" unless run

        PanoramicRun.transaction { persist_standalone_observation!(run, pv) }
      end
    rescue StandardError => error
      Rails.logger.error("Panoramic standalone checkpoint persistence failed (#{error.class}).")
      raise EvidencePersistenceError, "Panoramic checkpoint evidence could not be persisted", cause: error
    end

    def update_process_context_after_checkpoint!(pv, asset, safe_input, outcome)
      role = pv["boundary_role"]
      set_process_context(
        run_id: pv["run_id"],
        journey_id: pv["journey_id"],
        correlation_id: pv["correlation_id"],
        flow_id: pv["flow_id"],
        point_id: pv["point_id"],
        stage: pv["stage"],
        media_asset_id: asset&.id,
        ingress_id: role == "ingress" ? pv["observation_uuid"] : nil,
        last_egress_id: %w[handoff egress].include?(role) ? pv["observation_uuid"] : nil,
        error_id: role == "error" ? pv["observation_uuid"] : nil,
        paired_ingress_id: pv["paired_ingress_id"],
        boundary_uri: pv["boundary_uri"],
        last_gate_id: pv["gate_id"],
        last_gate_decision: pv["gate_id"].present? ? (safe_input["decision"].presence || outcome.to_s) : nil
      )
    end

    def transition_run_after_checkpoint!(run_id, point_id, outcome, obs_uuid, safe_uri)
      if %w[canceled interrupted duplicate].include?(outcome.to_s)
        finish_run!(run_id, outcome.to_s, terminal_id: obs_uuid, terminal_uri: safe_uri)
      elsif outcome.to_s == "entry"
        PanoramicRun.where(id: run_id, status: "held").update_all(status: "running", updated_at: Time.current)
      elsif point_id.to_s == "publication.complete" && outcome.to_s == "exit"
        canonical_outcome = PanoramicObservation.where(panoramic_run_id: run_id, checkpoint_id: "transcription.canonical_enqueue")
          .where.not(outcome: "entry").order(:observed_at, :id).last&.outcome
        if canonical_outcome.nil? || %w[exit skipped degraded].include?(canonical_outcome)
          finish_run!(run_id, "completed", terminal_id: obs_uuid, terminal_uri: safe_uri)
        elsif canonical_outcome.present?
          finish_run!(run_id, "failed", terminal_id: obs_uuid, terminal_uri: safe_uri)
        end
      elsif point_id.to_s == "transcription.canonical_enqueue" && outcome.to_s == "exit"
        PanoramicRun.where(id: run_id, status: "failed").update_all(
          status: "running", completed_at: nil, path_duration_ms: nil, updated_at: Time.current
        )
      elsif %w[deferred review_required held].include?(outcome.to_s)
        PanoramicRun.where(id: run_id, status: "running").update_all(status: "held", updated_at: Time.current)
      elsif outcome.to_s == "error"
        finish_run!(run_id, "failed", terminal_id: obs_uuid, terminal_uri: safe_uri)
      end
    end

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

    def add_route_measurements!(details, point_id, outcome, run_id)
      return unless gate_checkpoint?(point_id, run_id: run_id)

      details["gate_id"] ||= gate_identifier_for(point_id, run_id: run_id)
      return if outcome.to_s == "entry"

      continued = %w[released continue exit].include?(outcome.to_s)
      details["route_id"] ||= point_id.to_s
      details["decision"] ||= continued ? "continue" : "offramp"
      details["disposition"] ||= continued ? "continued" : outcome.to_s
      details["reason_code"] ||= gate_reason_code(details, outcome)
      details["eligible_count"] ||= 1
      details["continued_count"] ||= continued ? 1 : 0
      details["offramp_count"] ||= continued ? 0 : 1
    end

    def workflow_context_for(run_id:, point_id:, stage:, component:, outcome:, details:)
      run = PanoramicRun.find_by(id: run_id)
      return {} unless run

      previous = PanoramicObservation.where(panoramic_run_id: run_id).order(:observed_at, :id).last
      gate_history = PanoramicObservation.where(panoramic_run_id: run_id).where.not(decision: nil)
        .order(:observed_at, :id).last(MAX_GATE_CONTEXT_EVENTS).map { |observation| gate_context_entry(observation) }

      if gate_checkpoint?(point_id, run_id: run_id) && outcome.to_s != "entry"
        gate_history << {
          "checkpoint_id" => point_id.to_s,
          "gate_id" => gate_identifier_for(point_id, run_id: run_id),
          "stage" => stage.to_s,
          "component" => component.to_s,
          "decision" => details["decision"],
          "reason_code" => details["reason_code"],
          "disposition" => details["disposition"],
          "outcome" => outcome.to_s
        }.compact
        gate_history = gate_history.last(MAX_GATE_CONTEXT_EVENTS)
      end

      {
        "origin" => origin_context(run),
        "previous_checkpoint" => previous && {
          "observation_uuid" => previous.observation_uuid,
          "checkpoint_id" => previous.checkpoint_id,
          "stage" => previous.stage,
          "component" => previous.component,
          "outcome" => previous.outcome,
          "boundary_role" => previous.boundary_role,
          "boundary_uri" => previous.boundary_uri,
          "observed_at" => previous.observed_at.utc.iso8601(3)
        }.compact,
        "gate_history" => gate_history
      }
    end

    def origin_context(run)
      start_event = MediaAssetEvent.where(event_type: "panoramic_trail_started")
        .where("details -> 'pv' ->> 'run_id' = ?", run.id.to_s)
        .order(:created_at, :id).first
      stored_origin = start_event&.details&.dig("pv", "workflow_context", "origin")
      return stored_origin if stored_origin.present?

      stored_observation_origin = PanoramicObservation.where(panoramic_run_id: run.id)
        .order(:observed_at, :id).first&.workflow_context&.dig("origin")
      return stored_observation_origin if stored_observation_origin.present?

      {
        "checkpoint_id" => "intake.detected",
        "stage" => "intake",
        "component" => "media-pipeline",
        "ingress_id" => run.ingress_id,
        "boundary_uri" => run.ingress_boundary_uri,
        "actor_kind" => run.actor_kind,
        "intent_id" => run.intent_id,
        "trigger" => run.trigger,
        "workflow_id" => run.workflow_id,
        "flow_id" => run.flow_id,
        "surface_flow_id" => run.surface_flow_id,
        "contract_version" => run.contract_version,
        "started_at" => run.started_at.utc.iso8601(3)
      }.compact
    end

    def gate_context_entry(observation)
      {
        "checkpoint_id" => observation.checkpoint_id,
        "gate_id" => observation.gate_id,
        "stage" => observation.stage,
        "component" => observation.component,
        "decision" => observation.decision,
        "reason_code" => observation.reason_code,
        "disposition" => observation.disposition,
        "outcome" => observation.outcome,
        "observed_at" => observation.observed_at.utc.iso8601(3)
      }.compact
    end

    def gate_checkpoint?(point_id, run_id: nil)
      gate_identifier_for(point_id, run_id: run_id).present?
    end

    def gate_identifier_for(point_id, run_id: nil)
      definition = run_id.present? ? definition_for_run(run_id) : FLOW_DEFINITION
      node = definition.nodes.find do |candidate|
        candidate["kind"] == "gateway" && Array(candidate["checkpoint_ids"]).include?(point_id.to_s)
      end
      node&.fetch("id")
    end

    def instrumentation_location
      location = caller_locations(1, 32).find do |candidate|
        path = candidate.absolute_path.to_s
        path.start_with?("#{Rails.root}/app/") &&
          !path.end_with?("/app/services/panoramic_trail_service.rb") &&
          !path.end_with?("/app/services/panoramic_flow_pillar.rb")
      end
      code_location_for(location)
    end

    def exception_location(error)
      location = Array(error.backtrace_locations).find do |candidate|
        path = candidate.absolute_path.to_s
        path.start_with?("#{Rails.root}/app/") &&
          !path.end_with?("/app/services/panoramic_trail_service.rb") &&
          !path.end_with?("/app/services/panoramic_flow_pillar.rb")
      end
      code_location_for(location)
    end

    def code_location_for(location)
      return {} unless location

      {
        "path" => location.absolute_path.delete_prefix("#{Rails.root}/"),
        "method" => location.label,
        "line" => location.lineno
      }
    end

    def gate_reason_code(details, outcome)
      return details["reason_code"] if details["reason_code"].present?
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

    def finish_run!(run_id, status, terminal_id: nil, terminal_uri: nil)
      run = PanoramicRun.find_by(id: run_id)
      return unless run

      finished_at = Time.current
      attrs = {
        status: status,
        completed_at: finished_at,
        path_duration_ms: ((finished_at - run.started_at) * 1000).round(2)
      }
      attrs[:terminal_observation_id] = terminal_id if terminal_id.present?
      safe_term_uri = sanitize_boundary_uri(terminal_uri)
      attrs[:terminal_boundary_uri] = safe_term_uri if safe_term_uri.present?
      run.update!(attrs)
    end

    def job_context_available?
      context = Thread.current[:panoramic_job_context]
      context.present? && !context["consumed"]
    end

    def consume_job_context
      context = Thread.current[:panoramic_job_context]
      return {} unless context.present? && !context["consumed"]

      context["consumed"] = true
      context.slice("queue_wait_ms", "job_id", "causation_id").compact
    end

    def span_attributes(run_id, point_id, stage, component)
      definition = definition_for_run(run_id)
      run = PanoramicRun.find_by(id: run_id)
      attributes = {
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
      return attributes.compact unless run

      attributes.merge!(
        "pv.origin.actor_kind" => run.actor_kind,
        "pv.origin.intent_id" => run.intent_id,
        "pv.origin.trigger" => run.trigger,
        "pv.origin.ingress_id" => run.ingress_id,
        "pv.origin.boundary_uri" => run.ingress_boundary_uri,
        "pv.parent_run_id" => run.parent_run_id
      )
      origin_location = origin_context(run)["code_location"].to_h
      attributes["pv.origin.code.path"] = origin_location["path"] if origin_location["path"].present?
      attributes["pv.origin.code.method"] = origin_location["method"] if origin_location["method"].present?
      attributes["pv.origin.code.line"] = origin_location["line"] if origin_location["line"].present?
      gate_id = gate_identifier_for(point_id, run_id: run_id)
      attributes["pv.gate_id"] = gate_id if gate_id.present?
      location = instrumentation_location
      attributes["pv.code.path"] = location["path"] if location["path"].present?
      attributes["pv.code.method"] = location["method"] if location["method"].present?
      attributes["pv.code.line"] = location["line"] if location["line"].present?
      prior_gate = PanoramicObservation.where(panoramic_run_id: run_id).where.not(decision: nil)
        .order(:observed_at, :id).last
      if prior_gate
        attributes.merge!(
          "pv.prior_gate.checkpoint_id" => prior_gate.checkpoint_id,
          "pv.prior_gate.decision" => prior_gate.decision,
          "pv.prior_gate.reason_code" => prior_gate.reason_code,
          "pv.prior_gate.outcome" => prior_gate.outcome
        )
      end
      attributes.compact
    end

    def with_active_or_root_span(span_name, run_id: nil)
      span = OpenTelemetry::Trace.current_span
      return yield(span) if span&.context&.valid?

      tracer = OpenTelemetry.tracer_provider.tracer("media-pipeline.panoramic")
      attrs = run_id ? { "pv.run_id" => run_id } : {}
      tracer.in_span(span_name, attributes: attrs) { |root_span| yield(root_span) }
    end

    def attach_trace_context(pv, run_id)
      span = OpenTelemetry::Trace.current_span
      origin = run_trace_context(run_id)
      if span&.context&.valid?
        definition = definition_for_run(run_id)
        span.set_attribute("pv.run_id", run_id) if run_id.present?
        span.set_attribute("pv.workflow_id", definition.workflow_id)
        span.set_attribute("pv.flow_id", definition.flow_id)
        pv["trace_id"] = origin[:trace_id].presence || span.context.hex_trace_id
        pv["span_id"] = span.context.hex_span_id
      elsif origin[:trace_id].present?
        pv["trace_id"] = origin[:trace_id]
        pv["span_id"] = origin[:span_id]
      end
    end

    def persist_event(asset, event_type, details, duration_ms: nil)
      PanoramicRun.transaction { persist_event!(asset, event_type, details, duration_ms: duration_ms) }
    rescue StandardError => error
      Rails.logger.error("Panoramic trail evidence persistence failed (#{error.class}).")
      raise EvidencePersistenceError, "Panoramic trail evidence could not be persisted", cause: error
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

      create_observation_row!(run, pv, event: event, observed_at: event.created_at)
    end

    def persist_standalone_observation!(run, pv)
      create_observation_row!(run, pv, event: nil, observed_at: Time.current)
    end

    def create_observation_row!(run, pv, event:, observed_at:)
      PanoramicObservation.create!(
        observation_uuid: pv["observation_uuid"].presence || SecureRandom.uuid,
        panoramic_run: run,
        media_asset_event: event,
        journey_id: run.journey_id,
        correlation_id: run.correlation_id,
        checkpoint_id: pv.fetch("point_id"),
        stage: pv.fetch("stage"),
        component: pv.fetch("component"),
        surface_flow_id: pv["surface_flow_id"].presence || run.surface_flow_id,
        surface: pv["surface"],
        boundary_role: pv["boundary_role"],
        paired_ingress_id: pv["paired_ingress_id"],
        causation_id: pv["causation_id"],
        boundary_uri: pv["boundary_uri"],
        trace_id: pv["trace_id"],
        span_id: pv["span_id"],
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
        workflow_context: pv.fetch("workflow_context", {}),
        gate_id: pv["gate_id"],
        code_location: pv.fetch("code_location", {}),
        observed_at: observed_at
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
