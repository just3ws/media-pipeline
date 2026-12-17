# frozen_string_literal: true

class PanoramicRunQueryService
  RUN_ID_FORMAT = /\A[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\z/i

  class << self
    def fetch(run_id)
      raise ArgumentError, "Invalid Panoramic run ID" unless run_id.to_s.match?(RUN_ID_FORMAT)

      run = PanoramicRun.includes(media_asset: :media_target, panoramic_observations: :media_asset_event).find_by(id: run_id.to_s)
      raise ActiveRecord::RecordNotFound, "Panoramic run not found" unless run

      observations = run.panoramic_observations.sort_by { |observation| [observation.observed_at, observation.id] }
      start_event = MediaAssetEvent.where(event_type: "panoramic_trail_started")
        .where("details -> 'pv' ->> 'run_id' = ?", run.id.to_s).order(:created_at, :id).first
      events = observations.filter_map(&:media_asset_event).uniq
      points = observations.map { |observation| point_from_observation(observation) }
      points = legacy_points(run, events) if points.empty? && events.any?
      points = legacy_points(run, run.media_asset.media_asset_events.where("details -> 'pv' ->> 'run_id' = ?", run.id.to_s).order(:created_at, :id)) if points.empty? && run.media_asset
      derive_checkpoint_durations!(points)

      {
        run_id: run.id.to_s,
        run: run,
        start_event: start_event,
        asset: run.media_asset || start_event&.media_asset,
        metadata: start_event&.details&.dig("pv") || run_metadata(run),
        events: events,
        points: points
      }
    end

    def recent(limit: 100, workflow_id: nil, flow_id: nil, run_class: nil)
      runs = PanoramicRun.includes(media_asset: :media_target)
      runs = runs.where(workflow_id: workflow_id) if workflow_id.present?
      runs = runs.where(flow_id: flow_id) if flow_id.present?
      runs = runs.where(run_class: run_class) if run_class.present?
      runs.order(started_at: :desc, id: :desc).limit(limit)
    end

    private

    def point_from_observation(observation)
      event_pv = observation.media_asset_event&.details&.dig("pv")
      return event_pv.merge("event_id" => observation.media_asset_event_id,
        "created_at" => observation.observed_at, "duration_ms" => observation.duration_ms) if event_pv.present?

      {
        "run_id" => observation.panoramic_run_id,
        "journey_id" => observation.journey_id,
        "correlation_id" => observation.correlation_id,
        "point_id" => observation.checkpoint_id,
        "stage" => observation.stage,
        "component" => observation.component,
        "surface_flow_id" => observation.surface_flow_id,
        "surface" => observation.surface,
        "route_id" => observation.route_id,
        "decision" => observation.decision,
        "reason_code" => observation.reason_code,
        "disposition" => observation.disposition,
        "outcome" => observation.outcome,
        "attempt" => observation.attempt,
        "duration_ms" => observation.duration_ms,
        "queue_wait_ms" => observation.queue_wait_ms,
        "time_since_previous_ms" => observation.time_since_previous_ms,
        "handoff_latency_ms" => observation.handoff_latency_ms,
        "workflow_context" => observation.workflow_context,
        "gate_id" => observation.gate_id,
        "code_location" => observation.code_location,
        "observation_uuid" => observation.observation_uuid,
        "boundary_role" => observation.boundary_role,
        "paired_ingress_id" => observation.paired_ingress_id,
        "causation_id" => observation.causation_id,
        "boundary_uri" => observation.boundary_uri,
        "trace_id" => observation.trace_id,
        "span_id" => observation.span_id,
        "event_id" => observation.media_asset_event_id,
        "created_at" => observation.observed_at
      }.compact
    end

    def legacy_points(run, events)
      events.filter_map do |event|
        pv = event.details.to_h["pv"]
        pv.present? ? pv.merge("event_id" => event.id, "created_at" => event.created_at,
          "duration_ms" => event.duration_ms) : nil
      end
    end

    def run_metadata(run)
      {
        "run_id" => run.id,
        "journey_id" => run.journey_id,
        "correlation_id" => run.correlation_id,
        "workflow_id" => run.workflow_id,
        "flow_id" => run.flow_id,
        "contract_version" => run.contract_version,
        "run_class" => run.run_class,
        "intent_id" => run.intent_id,
        "actor_kind" => run.actor_kind,
        "trigger" => run.trigger,
        "fixture_key" => run.fixture_key,
        "code_revision" => run.code_revision,
        "boundary_uri" => run.ingress_boundary_uri
      }.compact
    end

    def derive_checkpoint_durations!(points)
      open_points = Hash.new { |hash, key| hash[key] = [] }
      points.each do |point|
        key = [point["stage"], point["point_id"]]
        if point["outcome"] == "entry"
          open_points[key] << point
        elsif point["duration_ms"].blank? && (entry = open_points[key].pop)
          point["duration_ms"] = ((point["created_at"] - entry["created_at"]) * 1000).round(2)
        end
      end
    end
  end
end
