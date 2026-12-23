# frozen_string_literal: true

require "json"

command, *args = ARGV
output = case command
when "audit"
  options = args.each_slice(2).to_h
  since = options["--since"] ? Time.iso8601(options["--since"]) : 7.days.ago
  PanoramicAuditService.report(since: since)
when "reconcile"
  apply = args.include?("--apply")
  flags = args.reject { |token| %w[--apply --dry-run].include?(token) }.each_slice(2).to_h
  PanoramicReconciliationService.reconcile(
    stale_run_hours: Integer(flags.fetch("--stale-hours", 24)),
    open_pair_minutes: Integer(flags.fetch("--open-minutes", 60)),
    apply: apply
  )
when "timeline"
  options = args.each_slice(2).to_h
  PanoramicWindowComparisonService.timeline(
    since: options["--since"] ? Time.iso8601(options["--since"]) : 7.days.ago,
    bucket_hours: Integer(options.fetch("--bucket-hours", 24)),
    flow_id: options["--flow"] || PanoramicFlowRegistry.default.flow_id
  )
when "diff-windows"
  options = args.each_slice(2).to_h
  flow_id = options["--flow"] || PanoramicFlowRegistry.default.flow_id
  if options["--commit"].present?
    PanoramicWindowComparisonService.before_and_after_commit(
      sha: options["--commit"],
      hours: Integer(options.fetch("--hours", 48)),
      flow_id: flow_id
    )
  elsif options["--baseline-from"].present? && options["--baseline-to"].present? &&
      options["--candidate-from"].present? && options["--candidate-to"].present?
    PanoramicWindowComparisonService.compare(
      baseline_from: options["--baseline-from"], baseline_to: options["--baseline-to"],
      candidate_from: options["--candidate-from"], candidate_to: options["--candidate-to"],
      flow_id: flow_id
    )
  else
    PanoramicWindowComparisonService.preset(key: options.fetch("--preset", "72h"), flow_id: flow_id)
  end
when "catalog"
  PanoramicCatalogService.load.as_json
when "staged"
  PanoramicStagedPathService.report
when "flows", "census"
  PanoramicFlowPillar.census
when "runs"
  PanoramicRunQueryService.recent(limit: Integer(args.fetch(0, 30))).map do |run|
    { run_id: run.id.to_s, journey_id: run.journey_id.to_s,
      workflow_id: run.workflow_id, flow_id: run.flow_id, surface_flow_id: run.surface_flow_id,
      contract_version: run.contract_version, run_class: run.run_class,
      intent_id: run.intent_id, actor_kind: run.actor_kind, trigger: run.trigger,
      ingress_id: run.ingress_id&.to_s, boundary_uri: run.ingress_boundary_uri,
      status: run.status, started_at: run.started_at.utc.iso8601,
      completed_at: run.completed_at&.utc&.iso8601 }
  end
when "journey"
  journey_id = args.fetch(0)
  runs = PanoramicRun.where(journey_id: journey_id).order(:started_at)
  runs.map do |run|
    { run_id: run.id, parent_run_id: run.parent_run_id, parent_checkpoint_id: run.parent_checkpoint_id,
      journey_id: run.journey_id, correlation_id: run.correlation_id,
      ingress_id: run.ingress_id, terminal_observation_id: run.terminal_observation_id,
      causation_id: run.causation_id, ingress_boundary_uri: run.ingress_boundary_uri,
      terminal_boundary_uri: run.terminal_boundary_uri,
      workflow_id: run.workflow_id, flow_id: run.flow_id, status: run.status,
      started_at: run.started_at.utc.iso8601,
      observations: run.panoramic_observations.order(:observed_at, :id).map do |observation|
        { observation_uuid: observation.observation_uuid, boundary_role: observation.boundary_role,
          paired_ingress_id: observation.paired_ingress_id, causation_id: observation.causation_id,
          boundary_uri: observation.boundary_uri, trace_id: observation.trace_id, span_id: observation.span_id,
          event_id: observation.media_asset_event_id, checkpoint_id: observation.checkpoint_id,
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
    Usage: mp panoramic <audit [--since ISO8601] | reconcile [--apply] [--stale-hours N] [--open-minutes N] | catalog | staged | flows | runs [limit] | journey <journey-uuid> | compare <baseline-run-uuid> <candidate-run-uuid> | calibrate <workflow-id> [--flow flow-id] [--class operational|control] [--since ISO8601] | evaluate-slos | verify-scheduling | prove-scheduling | prove-subprocess>
    Read commands never start workers. evaluate-slos records policy-window results; the default policy file is calibration-only and sends no Alerts.
  USAGE
end

puts JSON.pretty_generate(output)
