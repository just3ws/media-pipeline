# frozen_string_literal: true

require "panoramic_view"

class PanoramicCalibrationService
  RUN_CLASSES = PanoramicView::Calibration::RUN_CLASSES
  PERCENTILES = PanoramicView::Calibration::PERCENTILES

  def self.report(workflow_id:, flow_id: nil, run_class: "operational", since: nil, include_downstream: false)
    PanoramicView::Calibration.validate_cohort!(run_class)

    runs = PanoramicRun.where(workflow_id: workflow_id, run_class: run_class)
    runs = runs.where(flow_id: flow_id) if flow_id.present?
    runs = runs.where("started_at >= ?", since) if since.present?
    run_ids = runs.pluck(:id)
    path_durations = runs.where(status: "completed").where.not(path_duration_ms: nil).pluck(:path_duration_ms).map(&:to_f)
    observations = PanoramicObservation.where(panoramic_run_id: run_ids)
    checkpoints = build_checkpoint_summaries(observations)
    canonical = if include_downstream && flow_id.present?
      CanonicalTranscriptionStatusService.calibration(
        workflow_id: workflow_id, flow_id: flow_id, run_class: run_class, since: since
      )
    else
      { "state" => "not_requested", "checkpoints" => [] }
    end
    downstream_checkpoints = Array(canonical["checkpoints"]).map do |checkpoint|
      {
        checkpoint_id: checkpoint["checkpoint_id"],
        observation_count: checkpoint["observation_count"],
        duration: checkpoint["duration_ms"],
        queue_wait: { sample_count: 0 },
        inter_marker_latency: { sample_count: 0 },
        handoff_latency: { sample_count: 0 },
        outcomes: checkpoint["outcomes"],
        routes: {},
        offramp_reasons: {}
      }
    end

    {
      workflow_id: workflow_id,
      flow_id: flow_id,
      run_class: run_class,
      run_count: runs.count,
      journey_count: runs.distinct.count(:journey_id),
      run_outcomes: runs.group(:status).count,
      path_duration: distribution(path_durations),
      since: since,
      checkpoints: checkpoints + downstream_checkpoints,
      canonical_state: canonical["state"],
      canonical_run_count: canonical["run_count"] || 0,
      canonical_journey_count: canonical["journey_count"] || 0
    }
  end

  def self.build_checkpoint_summaries(observations)
    rows = observations.pluck(
      :checkpoint_id, :duration_ms, :queue_wait_ms, :time_since_previous_ms,
      :handoff_latency_ms, :outcome, :route_id, :eligible_count, :continued_count,
      :offramp_count, :reason_code
    )
    grouped = rows.group_by(&:first)
    grouped.keys.sort.map { |cid| summarize_checkpoint(cid, grouped[cid]) }
  end
  private_class_method :build_checkpoint_summaries

  def self.summarize_checkpoint(checkpoint_id, rows)
    outcomes = Hash.new(0)
    routes = Hash.new { |h, k| h[k] = { eligible: 0, continued: 0, offramped: 0 } }
    reasons = Hash.new(0)
    durations, waits, markers, handoffs = [], [], [], []

    rows.each do |_cid, dur, wait, marker, handoff, outcome, rid, elig, cont, off, reason|
      durations << dur.to_f if dur
      waits << wait.to_f if wait
      markers << marker.to_f if marker
      handoffs << handoff.to_f if handoff
      outcomes[outcome] += 1
      next unless rid

      routes[rid][:eligible] += elig.to_i
      routes[rid][:continued] += cont.to_i
      routes[rid][:offramped] += off.to_i
      reasons[[rid, reason]] += 1 if reason
    end

    {
      checkpoint_id: checkpoint_id, observation_count: rows.size,
      duration: distribution(durations), queue_wait: distribution(waits),
      inter_marker_latency: distribution(markers), handoff_latency: distribution(handoffs),
      outcomes: outcomes, routes: routes, offramp_reasons: reasons
    }
  end
  private_class_method :summarize_checkpoint

  def self.distribution(values)
    PanoramicView::Calibration.distribution(values)
  end
  private_class_method :distribution

  def self.percentile(sorted, quantile)
    PanoramicView::Calibration.percentile(sorted, quantile)
  end
  private_class_method :percentile
end
