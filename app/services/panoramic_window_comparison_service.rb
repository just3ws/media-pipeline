# frozen_string_literal: true

require "open3"

# Compares Panoramic View telemetry between two temporal windows or before/after
# a specific git commit, correlating KPI deltas and per-checkpoint shifts with
# deployed code_revision markers and git history.
class PanoramicWindowComparisonService
  SHA_PATTERN = /\A[0-9a-f]{7,40}\z/i
  FAILURE_OUTCOMES = %w[error failed].freeze

  class InvalidCommit < ArgumentError; end

  class << self
    def compare(baseline_from:, baseline_to:, candidate_from:, candidate_to:,
                workflow_id: "media-publication", flow_id: PanoramicFlowRegistry::DEFAULT_FLOW_ID,
                run_class: "operational")
      b_from = coerce_time!(baseline_from)
      b_to = coerce_time!(baseline_to)
      c_from = coerce_time!(candidate_from)
      c_to = coerce_time!(candidate_to)
      raise ArgumentError, "Window end must follow start" if b_to <= b_from || c_to <= c_from

      baseline = window_snapshot(
        from: b_from, to: b_to, workflow_id: workflow_id, flow_id: flow_id, run_class: run_class
      )
      candidate = window_snapshot(
        from: c_from, to: c_to, workflow_id: workflow_id, flow_id: flow_id, run_class: run_class
      )

      commits = commits_between(from: [b_from, c_from].min, to: [b_to, c_to].max).map do |commit|
        ts = Time.iso8601(commit[:committed_at])
        band = classify_commit_band(ts, baseline_from: b_from, baseline_to: b_to,
                                    candidate_from: c_from, candidate_to: c_to)
        commit.merge(band: band)
      end

      {
        workflow_id: workflow_id,
        flow_id: flow_id,
        run_class: run_class,
        baseline: baseline,
        candidate: candidate,
        deltas: build_kpi_deltas(baseline: baseline, candidate: candidate),
        checkpoints: merge_checkpoints(baseline[:checkpoints], candidate[:checkpoints]),
        code_changes: commits
      }
    end

    def before_and_after_commit(sha:, hours: 48, workflow_id: "media-publication",
                                flow_id: PanoramicFlowRegistry::DEFAULT_FLOW_ID,
                                run_class: "operational", now: Time.current)
      info = resolve_commit(sha)
      commit_time = Time.iso8601(info[:committed_at])
      span = [hours.to_i, 1].max.hours
      c_to = [commit_time + span, now].min
      raise ArgumentError, "Commit occurred at or after comparison upper bound" if c_to <= commit_time

      result = compare(
        baseline_from: commit_time - span,
        baseline_to: commit_time,
        candidate_from: commit_time,
        candidate_to: c_to,
        workflow_id: workflow_id,
        flow_id: flow_id,
        run_class: run_class
      )
      result.merge(anchor_commit: info.merge(hours: span.in_hours.round))
    end

    def preset(key:, workflow_id: "media-publication", flow_id: PanoramicFlowRegistry::DEFAULT_FLOW_ID,
               run_class: "operational", now: Time.current)
      hours = case key.to_s
      when "24h" then 24
      when "72h" then 72
      when "7d" then 168
      else raise ArgumentError, "Unknown preset window: #{key}"
      end
      span = hours.hours
      compare(
        baseline_from: now - (span * 2),
        baseline_to: now - span,
        candidate_from: now - span,
        candidate_to: now,
        workflow_id: workflow_id,
        flow_id: flow_id,
        run_class: run_class
      ).merge(preset_key: key.to_s)
    end

    def timeline(since: 7.days.ago, bucket_hours: 24, workflow_id: "media-publication",
                 flow_id: PanoramicFlowRegistry::DEFAULT_FLOW_ID, run_class: "operational",
                 now: Time.current)
      step = [bucket_hours.to_i, 1].max.hours
      start_at = since.respond_to?(:to_time) ? since.to_time.utc : Time.iso8601(since.to_s).utc
      end_at = now.utc

      runs = PanoramicRun.where(workflow_id: workflow_id, run_class: run_class)
      runs = runs.where(flow_id: flow_id) if flow_id.present?
      runs = runs.where(started_at: start_at..end_at).order(:started_at).to_a

      error_times = PipelineErrorOccurrence.joins(:pipeline_error)
        .where.not("pipeline_errors.source LIKE ?", "%runner%")
        .where(occurred_at: start_at..end_at)
        .pluck(:occurred_at)
      commits = commits_between(from: start_at, to: end_at)

      buckets = []
      cursor = start_at
      while cursor < end_at
        bucket_end = [cursor + step, end_at].min
        bucket_runs = runs.select { |r| r.started_at >= cursor && r.started_at < bucket_end }
        durations = bucket_runs.select { |r| r.status == "completed" && r.path_duration_ms.present? }
          .map { |r| r.path_duration_ms.to_f }
        bucket_commits = commits.select do |c|
          ts = Time.iso8601(c[:committed_at])
          ts >= cursor && ts < bucket_end
        end
        bucket_errors = error_times.count { |ts| ts >= cursor && ts < bucket_end }

        buckets << {
          from: cursor.iso8601,
          to: bucket_end.iso8601,
          label: step >= 24.hours ? cursor.strftime("%b %d") : cursor.strftime("%b %d %H:%M"),
          runs_total: bucket_runs.size,
          completed: bucket_runs.count { |r| r.status == "completed" },
          failed: bucket_runs.count { |r| r.status == "failed" },
          held: bucket_runs.count { |r| r.status == "held" },
          path_p95_ms: PanoramicView::Calibration.distribution(durations).dig(:percentiles, :p95),
          error_occurrences: bucket_errors,
          revisions: bucket_runs.filter_map(&:code_revision).uniq,
          code_changes: bucket_commits
        }
        cursor = bucket_end
      end

      {
        workflow_id: workflow_id,
        flow_id: flow_id,
        run_class: run_class,
        since: start_at.iso8601,
        until: end_at.iso8601,
        bucket_hours: step.in_hours.round,
        buckets: buckets
      }
    end

    def recent_commits(limit: 25)
      stdout, _err, status = Open3.capture3(
        "git", "-C", Rails.root.to_s, "log", "-n", limit.to_i.clamp(1, 100).to_s,
        "--format=%H%x09%cI%x09%s"
      )
      return [] unless status.success?

      parse_commit_lines(stdout)
    rescue StandardError
      []
    end

    private

    def window_snapshot(from:, to:, workflow_id:, flow_id:, run_class:)
      runs = PanoramicRun.where(workflow_id: workflow_id, run_class: run_class)
      runs = runs.where(flow_id: flow_id) if flow_id.present?
      runs = runs.where(started_at: from..to)

      run_ids = runs.pluck(:id)
      outcomes = runs.group(:status).count
      completed = outcomes["completed"].to_i
      failed = outcomes["failed"].to_i
      denom = completed + failed
      completion_rate = denom.positive? ? ((100.0 * completed) / denom).round(2) : nil

      path_durations = runs.where(status: "completed").where.not(path_duration_ms: nil)
        .pluck(:path_duration_ms).map(&:to_f)
      path_dist = PanoramicView::Calibration.distribution(path_durations)

      obs_scope = PanoramicObservation.where(panoramic_run_id: run_ids)
      checkpoints = summarize_local_checkpoints(obs_scope)
      error_count = PipelineErrorOccurrence.joins(:pipeline_error)
        .where.not("pipeline_errors.source LIKE ?", "%runner%")
        .where(occurred_at: from..to)
        .count
      revisions = runs.where.not(code_revision: nil).group(:code_revision).count

      {
        from: from.utc.iso8601,
        to: to.utc.iso8601,
        run_count: run_ids.size,
        journey_count: runs.distinct.count(:journey_id),
        run_outcomes: outcomes,
        completed_count: completed,
        failed_count: failed,
        held_count: outcomes["held"].to_i,
        completion_rate_pct: completion_rate,
        path_duration_p50_ms: path_dist.dig(:percentiles, :p50),
        path_duration_p95_ms: path_dist.dig(:percentiles, :p95),
        error_occurrences_count: error_count,
        revisions: revisions,
        checkpoints: checkpoints
      }
    end

    def summarize_local_checkpoints(observations)
      rows = observations.pluck(:checkpoint_id, :duration_ms, :queue_wait_ms, :handoff_latency_ms, :outcome)
      grouped = rows.group_by(&:first)
      grouped.transform_values do |entries|
        durations = entries.filter_map { |_, dur, _, _, _| dur&.to_f }
        dist = PanoramicView::Calibration.distribution(durations)
        outcomes = entries.each_with_object(Hash.new(0)) { |(_, _, _, _, outcome), acc| acc[outcome.to_s] += 1 }
        non_entry = outcomes.sum { |k, v| k == "entry" ? 0 : v }
        failed = FAILURE_OUTCOMES.sum { |k| outcomes[k].to_i }
        {
          observation_count: entries.size,
          outcomes: outcomes,
          p50_ms: dist.dig(:percentiles, :p50),
          p95_ms: dist.dig(:percentiles, :p95),
          failure_rate_pct: non_entry.positive? ? ((100.0 * failed) / non_entry).round(2) : nil
        }
      end
    end

    def build_kpi_deltas(baseline:, candidate:)
      {
        run_count: metric_delta(baseline[:run_count], candidate[:run_count]),
        completed_count: metric_delta(baseline[:completed_count], candidate[:completed_count]),
        failed_count: metric_delta(baseline[:failed_count], candidate[:failed_count]),
        completion_rate_pct: metric_delta(baseline[:completion_rate_pct], candidate[:completion_rate_pct]),
        path_duration_p50_ms: metric_delta(baseline[:path_duration_p50_ms], candidate[:path_duration_p50_ms]),
        path_duration_p95_ms: metric_delta(baseline[:path_duration_p95_ms], candidate[:path_duration_p95_ms]),
        error_occurrences_count: metric_delta(baseline[:error_occurrences_count], candidate[:error_occurrences_count])
      }
    end

    def metric_delta(before, after)
      return { baseline: before, candidate: after, delta: nil, pct_change: nil } if before.nil? || after.nil?

      diff = (after.to_f - before.to_f).round(2)
      pct = before.to_f.zero? ? nil : ((diff / before.to_f) * 100.0).round(1)
      { baseline: before, candidate: after, delta: diff, pct_change: pct }
    end

    def merge_checkpoints(baseline_cps, candidate_cps)
      (baseline_cps.keys | candidate_cps.keys).sort.map do |cp|
        b = baseline_cps[cp]
        c = candidate_cps[cp]
        {
          checkpoint_id: cp,
          baseline: b,
          candidate: c,
          count_delta: c && b ? c[:observation_count] - b[:observation_count] : nil,
          p50_delta_ms: delta_float(b&.dig(:p50_ms), c&.dig(:p50_ms)),
          p95_delta_ms: delta_float(b&.dig(:p95_ms), c&.dig(:p95_ms)),
          failure_rate_delta_pct: delta_float(b&.dig(:failure_rate_pct), c&.dig(:failure_rate_pct)),
          state: if b && c
            "observed_in_both"
                 elsif b
            "only_in_baseline"
                 else
            "only_in_candidate"
                 end
        }
      end
    end

    def delta_float(before, after)
      return nil if before.nil? || after.nil?

      (after.to_f - before.to_f).round(2)
    end

    def resolve_commit(sha)
      ref = sha.to_s.strip
      raise InvalidCommit, "Invalid commit SHA format" unless ref.match?(SHA_PATTERN)

      stdout, _err, status = Open3.capture3(
        "git", "-C", Rails.root.to_s, "show", "-s", "--format=%H%x09%cI%x09%s", ref
      )
      parsed = status.success? ? parse_commit_lines(stdout).first : nil
      raise InvalidCommit, "Commit not found: #{ref}" unless parsed

      parsed
    end

    def commits_between(from:, to:)
      stdout, _err, status = Open3.capture3(
        "git", "-C", Rails.root.to_s, "log",
        "--after=#{from.utc.iso8601}",
        "--before=#{to.utc.iso8601}",
        "--format=%H%x09%cI%x09%s",
        "-n", "60"
      )
      return [] unless status.success?

      parse_commit_lines(stdout)
    rescue StandardError
      []
    end

    def parse_commit_lines(stdout)
      stdout.to_s.lines.filter_map do |line|
        full_sha, committed_at, subject = line.chomp.split("\t", 3)
        next unless full_sha&.match?(SHA_PATTERN) && committed_at.present?

        {
          sha: full_sha,
          short_sha: full_sha[0, 7],
          committed_at: Time.iso8601(committed_at).utc.iso8601,
          subject: subject.to_s
        }
      end
    end

    def classify_commit_band(ts, baseline_from:, baseline_to:, candidate_from:, candidate_to:)
      if ts >= baseline_to && ts <= candidate_from
        "between_windows"
      elsif ts >= baseline_from && ts < baseline_to
        "during_baseline"
      elsif ts > candidate_from && ts <= candidate_to
        "during_candidate"
      else
        "spanning"
      end
    end

    def coerce_time!(value)
      return value.utc if value.respond_to?(:utc)

      Time.iso8601(value.to_s).utc
    end
  end
end
