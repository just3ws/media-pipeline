# frozen_string_literal: true

require "yaml"

class PanoramicSloEvaluator
  POLICY_PATH = Rails.root.join("config/panoramic_slo_policies.yml")

  def self.evaluate(now: Time.current)
    policy_file = YAML.safe_load_file(POLICY_PATH, aliases: false).deep_stringify_keys
    minimum_samples = Integer(policy_file.fetch("minimum_samples", 30))
    Array(policy_file.fetch("policies")).map do |policy|
      policy = policy.deep_stringify_keys
      evaluate_policy(policy, minimum_samples: minimum_samples, now: now,
        active: policy_file["mode"] == "active")
    end
  end

  def self.evaluate_policy(policy, minimum_samples:, now:, active: false)
    window_minutes = Integer(policy.fetch("window_minutes", 60))
    window_end = now.change(sec: 0)
    window_start = window_end - window_minutes.minutes
    workflow_id = policy.fetch("workflow_id")
    flow_id = policy.fetch("flow_id")
    checkpoint_id = policy["checkpoint_id"]
    metric = policy.fetch("metric")
    measurement_source_state = "local"
    if checkpoint_id.to_s.start_with?("canonical_transcription.") && checkpoint_id != "transcription.canonical_enqueue"
      report = CanonicalTranscriptionStatusService.calibration(
        workflow_id: workflow_id, flow_id: flow_id, run_class: "operational", since: window_start
      )
      measurement_source_state = report["state"]
      checkpoint = Array(report["checkpoints"]).find { |item| item["checkpoint_id"] == checkpoint_id }
      outcomes = checkpoint.to_h["outcomes"].to_h
      if %w[checkpoint_duration_ms path_duration_ms].include?(metric)
        distribution = checkpoint.to_h["duration_ms"].to_h
        sample_count = distribution["sample_count"].to_i
        percentile_95 = distribution.dig("percentiles", "p95")
        values = percentile_95 ? [percentile_95.to_f] : []
      elsif metric == "checkpoint_success_rate"
        sample_count = outcomes.values.sum
        completed = outcomes.fetch("done", 0).to_i
        values = sample_count.zero? ? [] : [100.0 * completed / sample_count]
      elsif metric == "path_completion_rate" && checkpoint_id == "canonical_transcription.complete"
        sample_count = outcomes.fetch("done", 0).to_i + outcomes.fetch("failed", 0).to_i
        completed = outcomes.fetch("done", 0).to_i
        values = sample_count.zero? ? [] : [100.0 * completed / sample_count]
      else
        raise ArgumentError, "Unsupported Context Engine checkpoint metric: #{metric}"
      end
    elsif metric == "path_completion_rate"
      eligible_runs = PanoramicRun.where(workflow_id: workflow_id, flow_id: flow_id, run_class: "operational",
        started_at: window_start...window_end)
      eligible_runs = eligible_runs.where.not(status: %w[canceled interrupted duplicate])
      sample_count = eligible_runs.count
      completed = eligible_runs.where(status: "completed", completed_at: window_start...window_end).count
      values = sample_count.zero? ? [] : [100.0 * completed / sample_count]
    elsif metric == "path_duration_ms"
      completed_runs = PanoramicRun.where(workflow_id: workflow_id, flow_id: flow_id, run_class: "operational",
        status: "completed", completed_at: window_start...window_end).where.not(path_duration_ms: nil)
      values = completed_runs.pluck(:path_duration_ms).map(&:to_f)
      sample_count = values.length
    else
      observations = PanoramicObservation.joins(:panoramic_run)
        .where(panoramic_runs: { workflow_id: workflow_id, flow_id: flow_id, run_class: "operational" })
        .where(observed_at: window_start...window_end)
      observations = observations.where(checkpoint_id: checkpoint_id) if checkpoint_id.present?
      observations = observations.where.not(outcome: %w[entry canceled interrupted duplicate]) if metric == "checkpoint_success_rate"
      values = metric_values(observations, metric)
      sample_count = observations.count
    end
    target = active ? policy["target"] : nil
    state = if target.blank?
      "calibration"
    elsif sample_count < minimum_samples
      "insufficient_data"
    elsif target_met?(values, metric, target)
      "met"
    else
      "breached"
    end
    observed = aggregate(values, metric)
    evaluation = PanoramicSloEvaluation.find_or_initialize_by(
      policy_id: policy.fetch("id"), policy_version: Integer(policy.fetch("version", 1)),
      window_started_at: window_start, window_ended_at: window_end
    )
    alert_rule = active ? policy.fetch("alert", {}).to_h : { "enabled" => false }
    sustain_windows = [Integer(alert_rule.fetch("sustain_windows", 3)), 1].max
    prior_breaches = PanoramicSloEvaluation.where(
      policy_id: policy.fetch("id"),
      policy_version: Integer(policy.fetch("version", 1)),
      state: "breached"
    ).where("window_ended_at < ?", window_end).order(window_ended_at: :desc).limit(sustain_windows - 1).to_a
    consecutive = prior_breaches.length == sustain_windows - 1 &&
      (prior_breaches.first.nil? || window_end - prior_breaches.first.window_ended_at <= window_minutes.minutes) &&
      prior_breaches.each_cons(2).all? do |newer, older|
      newer.window_ended_at - older.window_ended_at <= window_minutes.minutes
    end
    action = alert_rule.fetch("action", "dashboard_badge")
    raise ArgumentError, "Unsupported Panoramic Alert action: #{action}" unless action == "dashboard_badge"
    alert_active = alert_rule["enabled"] == true && state == "breached" &&
      sample_count >= minimum_samples && (sustain_windows == 1 || consecutive)
    alert_state = if alert_rule["enabled"] != true
      "disabled"
    elsif state == "insufficient_data" || state == "calibration"
      "waiting_for_data"
    elsif state != "breached"
      "clear"
    elsif alert_active || evaluation.alerted_at.present?
      "active"
    else
      "sustaining"
    end
    evaluation.assign_attributes(
      workflow_id: workflow_id, flow_id: flow_id, checkpoint_id: checkpoint_id,
      state: state, sample_count: sample_count, observed_value: observed,
      target_value: target,
      alerted_at: alert_active ? (evaluation.alerted_at || now) : nil,
      details: {
        "metric" => metric,
        "minimum_samples" => minimum_samples,
        "measurement_source_state" => measurement_source_state,
        "alert" => {
          "state" => alert_state,
          "severity" => alert_rule["severity"],
          "sustain_windows" => sustain_windows,
          "action" => action
        }
      }
    )
    evaluation.save!
    evaluation
  end
  private_class_method :evaluate_policy

  def self.metric_values(observations, metric)
    case metric
    when "checkpoint_duration_ms", "handoff_latency_ms", "queue_wait_ms"
      column = metric == "checkpoint_duration_ms" ? :duration_ms : metric.to_sym
      observations.pluck(column).compact.map(&:to_f)
    when "checkpoint_success_rate"
      outcomes = observations.group(:outcome).count
      total = outcomes.values.sum
      return [] if total.zero?

      [100.0 * outcomes.fetch("exit", 0) / total]
    else
      raise ArgumentError, "Unsupported Panoramic SLI metric: #{metric}"
    end
  end
  private_class_method :metric_values

  def self.aggregate(values, metric)
    return nil if values.empty?
    return values.first if metric.end_with?("rate")

    values.sort[(0.95 * (values.length - 1)).round]
  end
  private_class_method :aggregate

  def self.target_met?(values, metric, target)
    value = aggregate(values, metric)
    metric.end_with?("rate") ? value >= target.to_f : value <= target.to_f
  end
  private_class_method :target_met?
end
