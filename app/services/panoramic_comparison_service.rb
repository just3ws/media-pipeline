# frozen_string_literal: true

class PanoramicComparisonService
  class IncompatibleRuns < StandardError; end

  def self.compare(baseline_run_id:, candidate_run_id:)
    baseline = PanoramicRunQueryService.fetch(baseline_run_id)
    candidate = PanoramicRunQueryService.fetch(candidate_run_id)
    baseline_workflow = baseline[:metadata]["workflow_id"] || baseline[:run]&.workflow_id
    candidate_workflow = candidate[:metadata]["workflow_id"] || candidate[:run]&.workflow_id
    raise IncompatibleRuns, "Runs belong to different workflows" unless baseline_workflow == candidate_workflow

    baseline_flow = baseline[:metadata]["flow_id"] || baseline[:run]&.flow_id
    candidate_flow = candidate[:metadata]["flow_id"] || candidate[:run]&.flow_id
    expected_checkpoints = [baseline_flow, candidate_flow].compact.flat_map do |flow_id|
      PanoramicFlowRegistry.fetch(flow_id).expected_checkpoints
    end.uniq
    baseline_points = checkpoint_summary(baseline[:points]).merge(canonical_checkpoint_summary(baseline))
    candidate_points = checkpoint_summary(candidate[:points]).merge(canonical_checkpoint_summary(candidate))
    checkpoint_ids = (expected_checkpoints | baseline_points.keys | candidate_points.keys).sort

    {
      workflow_id: baseline_workflow,
      baseline: run_summary(baseline, baseline_flow),
      candidate: run_summary(candidate, candidate_flow),
      cross_version: baseline_flow != candidate_flow,
      checkpoints: checkpoint_ids.map do |checkpoint_id|
        before = baseline_points[checkpoint_id]
        after = candidate_points[checkpoint_id]
        {
          checkpoint_id: checkpoint_id,
          baseline: before,
          candidate: after,
          duration_delta_ms: delta(after&.dig(:duration_ms), before&.dig(:duration_ms)),
          queue_wait_delta_ms: delta(after&.dig(:queue_wait_ms), before&.dig(:queue_wait_ms)),
          handoff_latency_delta_ms: delta(after&.dig(:handoff_latency_ms), before&.dig(:handoff_latency_ms)),
          outcome_changed: before && after && before[:outcome] != after[:outcome],
          state: compare_state(before, after)
        }
      end
    }
  end

  def self.checkpoint_summary(points)
    points.group_by { |point| point["point_id"] }.transform_values do |markers|
      terminal = markers.reverse.find { |point| point["outcome"] != "entry" } || markers.last
      durations = markers.filter_map { |point| point["duration_ms"]&.to_f }
      {
        outcome: terminal["outcome"],
        component: terminal["component"],
        attempts: markers.filter { |point| point["outcome"] == "entry" }.map { |point| point["attempt"].to_i }.uniq.length.clamp(1, 100),
        duration_ms: durations.last,
        queue_wait_ms: markers.filter_map { |point| point["queue_wait_ms"]&.to_f }.first,
        handoff_latency_ms: markers.filter_map { |point| point["handoff_latency_ms"]&.to_f }.first,
        event_ids: markers.map { |point| point["event_id"] }
      }
    end
  end
  private_class_method :checkpoint_summary

  def self.canonical_checkpoint_summary(run_data)
    return {} unless run_data[:asset]

    status = CanonicalTranscriptionStatusService.fetch(run_data[:asset].video_id)
    stages = Array(status["stages"]).select { |stage| stage["panoramic_run_id"].to_s == run_data[:run_id] }
    checkpoints = stages.index_by { |stage| "canonical_transcription.#{stage['stage']}" }
      .transform_values do |stage|
        {
          outcome: stage["status"],
          component: "context-engine",
          attempts: 1,
          duration_ms: stage["duration_ms"]&.to_f,
          queue_wait_ms: nil,
          handoff_latency_ms: nil,
          event_ids: [stage["id"]]
        }
      end
    correlation = Array(status["panoramic_correlations"]).find { |item| item["run_id"].to_s == run_data[:run_id] }
    if correlation && stages.any? && stages.all? { |stage| %w[done failed skipped].include?(stage["status"]) }
      outcome = stages.any? { |stage| stage["status"] == "failed" } ? "failed" : "done"
      finished_at = stages.filter_map { |stage| Time.iso8601(stage["finished_at"]) if stage["finished_at"].present? }.max
      started_at_value = correlation["panoramic_started_at"].presence || correlation["created_at"]
      started_at = Time.iso8601(started_at_value) if started_at_value.present?
      checkpoints["canonical_transcription.complete"] = {
        outcome: outcome,
        component: "context-engine",
        attempts: 1,
        duration_ms: started_at && finished_at ? ((finished_at - started_at) * 1000).round(2) : nil,
        queue_wait_ms: nil,
        handoff_latency_ms: nil,
        event_ids: stages.map { |stage| stage["id"] }
      }
    end
    checkpoints
  rescue StandardError
    {}
  end
  private_class_method :canonical_checkpoint_summary

  def self.run_summary(run_data, flow_id)
    run = run_data[:run]
    metadata = run_data[:metadata]
    {
      run_id: run_data[:run_id],
      flow_id: flow_id,
      contract_version: run&.contract_version || (PanoramicFlowRegistry.fetch(flow_id).contract_version if flow_id.present?),
      run_class: metadata["run_class"] || run&.run_class || "legacy",
      target: run_data[:asset]&.media_target&.slug,
      status: run&.status || run_data[:asset]&.status,
      started_at: run_data[:start_event]&.created_at || run&.started_at,
      code_revision: metadata["code_revision"] || run&.code_revision,
      fixture_key: metadata["fixture_key"] || run&.fixture_key
    }
  end
  private_class_method :run_summary

  def self.delta(current, baseline)
    return nil if current.nil? || baseline.nil?

    (current.to_f - baseline.to_f).round(2)
  end
  private_class_method :delta

  def self.compare_state(before, after)
    return "not_observed_in_baseline" unless before
    return "not_observed_in_candidate" unless after
    return "outcome_changed" if before[:outcome] != after[:outcome]

    "observed_in_both"
  end
  private_class_method :compare_state
end
