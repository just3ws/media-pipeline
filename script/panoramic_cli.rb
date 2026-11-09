# frozen_string_literal: true

require "json"

command, *args = ARGV
output = case command
when "runs"
  PanoramicRunQueryService.recent(limit: Integer(args.fetch(0, 30))).map do |event|
    pv = event.details.to_h.fetch("pv", {})
    { run_id: pv["run_id"], journey_id: pv["journey_id"], workflow_id: pv["workflow_id"],
      flow_id: pv["flow_id"], run_class: pv["run_class"], intent_id: pv["intent_id"],
      started_at: event.created_at.utc.iso8601 }
  end
when "journey"
  journey_id = args.fetch(0)
  runs = PanoramicRun.where(journey_id: journey_id).order(:started_at)
  runs.map do |run|
    { run_id: run.id, journey_id: run.journey_id, correlation_id: run.correlation_id,
      workflow_id: run.workflow_id, flow_id: run.flow_id, status: run.status,
      started_at: run.started_at.utc.iso8601,
      observations: run.panoramic_observations.order(:observed_at).map do |observation|
        { event_id: observation.media_asset_event_id, checkpoint_id: observation.checkpoint_id,
          gate_id: observation.gate_id, code_location: observation.code_location,
          component: observation.component, outcome: observation.outcome,
          reason_code: observation.reason_code, disposition: observation.disposition,
          workflow_context: observation.workflow_context,
          duration_ms: observation.duration_ms, queue_wait_ms: observation.queue_wait_ms,
          handoff_latency_ms: observation.handoff_latency_ms,
          time_since_previous_ms: observation.time_since_previous_ms }
      end }
  end
when "compare"
  PanoramicComparisonService.compare(baseline_run_id: args.fetch(0), candidate_run_id: args.fetch(1))
when "calibrate"
  workflow_id = args.fetch(0)
  options = args.drop(1).each_slice(2).to_h
  flow_id = options["--flow"] || PanoramicFlowRegistry.default.flow_id
  PanoramicCalibrationService.report(workflow_id: workflow_id,
    flow_id: flow_id, run_class: options.fetch("--class", "operational"),
    since: options["--since"] && Time.iso8601(options["--since"]), include_downstream: true)
when "evaluate-slos"
  PanoramicSloEvaluator.evaluate.map do |evaluation|
    { policy_id: evaluation.policy_id, version: evaluation.policy_version,
      workflow_id: evaluation.workflow_id, flow_id: evaluation.flow_id,
      checkpoint_id: evaluation.checkpoint_id, state: evaluation.state,
      sample_count: evaluation.sample_count, observed_value: evaluation.observed_value,
      target_value: evaluation.target_value }
  end
when "verify-scheduling"
  PanoramicSequenceSchedulerVerifier.verify_current_system!
when "prove-scheduling"
  PanoramicSequenceSchedulerVerifier.prove_scheduling_capabilities!(verbose: false)
when "prove-subprocess", "verify-subprocess"
  PanoramicSubprocessVerifier.prove!(verbose: false)
else
  abort <<~USAGE
    Usage: mp panoramic <runs [limit] | journey <journey-uuid> | compare <baseline-run-uuid> <candidate-run-uuid> | calibrate <workflow-id> [--flow flow-id] [--class operational|control] [--since ISO8601] | evaluate-slos | verify-scheduling | prove-scheduling | prove-subprocess>
    Read commands never start workers. evaluate-slos records policy-window results; the default policy file is calibration-only and sends no Alerts.
  USAGE
end

puts JSON.pretty_generate(output)
