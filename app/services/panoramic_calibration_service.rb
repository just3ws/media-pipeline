# frozen_string_literal: true

class PanoramicCalibrationService
  RUN_CLASSES = %w[operational control].freeze
  PERCENTILES = { p50: 0.50, p90: 0.90, p95: 0.95, p99: 0.99 }.freeze

  def self.report(workflow_id:, flow_id: nil, run_class: "operational", since: nil, include_downstream: false)
    raise ArgumentError, "Unknown run class" unless RUN_CLASSES.include?(run_class)

    runs = PanoramicRun.where(workflow_id: workflow_id, run_class: run_class)
    runs = runs.where(flow_id: flow_id) if flow_id.present?
    runs = runs.where("started_at >= ?", since) if since.present?
    run_ids = runs.pluck(:id)
    path_durations = runs.where(status: "completed").where.not(path_duration_ms: nil).pluck(:path_duration_ms).map(&:to_f)
    observations = PanoramicObservation.where(panoramic_run_id: run_ids)
    checkpoints = observations.group(:checkpoint_id).count.keys.sort.map do |checkpoint_id|
      samples = observations.where(checkpoint_id: checkpoint_id)
      durations = samples.where.not(duration_ms: nil).pluck(:duration_ms).map(&:to_f)
      queue_waits = samples.where.not(queue_wait_ms: nil).pluck(:queue_wait_ms).map(&:to_f)
      inter_marker = samples.where.not(time_since_previous_ms: nil).pluck(:time_since_previous_ms).map(&:to_f)
      handoffs = samples.where.not(handoff_latency_ms: nil).pluck(:handoff_latency_ms).map(&:to_f)
      outcomes = samples.group(:outcome).count
      routes = samples.where.not(route_id: nil)
      route_counts = routes.group(:route_id).pluck(
        :route_id,
        Arel.sql("COALESCE(SUM(eligible_count), 0)"),
        Arel.sql("COALESCE(SUM(continued_count), 0)"),
        Arel.sql("COALESCE(SUM(offramp_count), 0)")
      ).to_h do |route_id, eligible, continued, offramped|
        [route_id, { eligible: eligible.to_i, continued: continued.to_i, offramped: offramped.to_i }]
      end
      reasons = routes.where.not(reason_code: nil).group(:route_id, :reason_code).count
      {
        checkpoint_id: checkpoint_id,
        observation_count: samples.count,
        duration: distribution(durations),
        queue_wait: distribution(queue_waits),
        inter_marker_latency: distribution(inter_marker),
        handoff_latency: distribution(handoffs),
        outcomes: outcomes,
        routes: route_counts,
        offramp_reasons: reasons
      }
    end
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

  def self.distribution(values)
    sorted = values.sort
    return { sample_count: 0 } if sorted.empty?

    {
      sample_count: sorted.length,
      min: sorted.first.round(2),
      max: sorted.last.round(2),
      mean: (sorted.sum / sorted.length).round(2),
      percentiles: PERCENTILES.transform_values { |quantile| percentile(sorted, quantile).round(2) }
    }
  end
  private_class_method :distribution

  def self.percentile(sorted, quantile)
    return sorted.first if sorted.length == 1

    position = quantile * (sorted.length - 1)
    lower = position.floor
    upper = position.ceil
    sorted[lower] + ((sorted[upper] - sorted[lower]) * (position - lower))
  end
  private_class_method :percentile
end
