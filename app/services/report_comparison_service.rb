# frozen_string_literal: true

# ReportComparisonService compares two or more DailyActivityReport snapshots
# across KPIs, stage latencies, YouTube quota, series activity, ephemerality,
# Patreon staging, and failure sets without external AI dependencies.
class ReportComparisonService
  METRIC_KEYS = [
    { key: "published_count", label: "Published Videos", unit: "videos", higher_is_better: true },
    { key: "quota_spent_units", label: "YouTube Quota Spent", unit: "units", higher_is_better: false },
    { key: "failed_count", label: "Failures", unit: "events", higher_is_better: false },
    { key: "blocked_count", label: "Blocked Queue", unit: "assets", higher_is_better: false },
    { key: "hydrated", label: "Hydrated", unit: "assets", higher_is_better: true },
    { key: "transcribed", label: "Transcribed", unit: "assets", higher_is_better: true },
    { key: "enriched", label: "Enriched", unit: "assets", higher_is_better: true },
    { key: "uploaded", label: "Uploaded", unit: "videos", higher_is_better: true },
    { key: "avg_video_duration_ms", label: "Avg End-to-End Run", unit: "ms", higher_is_better: false },
    { key: "avg_queue_wait_ms", label: "Avg Queue Wait", unit: "ms", higher_is_better: false },
    { key: "patreon_staged", label: "Patreon Drafts Staged", unit: "drafts", higher_is_better: true },
    { key: "retired_to_vault", label: "Ephemerality Rotations", unit: "videos", higher_is_better: nil }
  ].freeze

  def self.compare(reports_or_ids)
    reports = resolve_reports(reports_or_ids)
    raise ArgumentError, "At least 2 reports are required for comparison." if reports.size < 2

    new(reports).compare
  end

  def self.resolve_reports(reports_or_ids)
    Array(reports_or_ids).filter_map do |item|
      if item.is_a?(DailyActivityReport)
        item
      elsif item.to_s.match?(/\A\d+\z/)
        DailyActivityReport.find_by(id: item.to_i)
      else
        date = Date.parse(item.to_s) rescue nil
        DailyActivityReport.daily.find_by(report_date: date) if date
      end
    end.uniq(&:id).sort_by { |r| [r.window_ended_at, r.id] }
  end

  def initialize(reports)
    @reports = reports
  end

  def compare
    snapshots = @reports.map { |r| extract_snapshot(r) }
    baseline = snapshots.first
    latest = snapshots.last

    kpi_deltas = METRIC_KEYS.map do |spec|
      b_val = baseline[:metrics][spec[:key]].to_f
      l_val = latest[:metrics][spec[:key]].to_f
      delta = (l_val - b_val).round(1)
      pct = b_val.zero? ? nil : ((delta / b_val) * 100.0).round(1)
      direction = delta.positive? ? "up" : (delta.negative? ? "down" : "flat")
      assessment = assess_delta(delta, spec[:higher_is_better])

      {
        "key" => spec[:key],
        "label" => spec[:label],
        "unit" => spec[:unit],
        "baseline_value" => format_num(b_val),
        "latest_value" => format_num(l_val),
        "delta" => format_num(delta),
        "pct_change" => pct,
        "direction" => direction,
        "assessment" => assessment,
        "series" => snapshots.map { |s| format_num(s[:metrics][spec[:key]].to_f) }
      }
    end

    {
      "reports" => snapshots.map { |s| s[:meta] },
      "baseline_id" => baseline[:meta]["id"],
      "latest_id" => latest[:meta]["id"],
      "kpi_deltas" => kpi_deltas,
      "stage_latency_diff" => compare_stage_latencies(baseline[:stage_avgs], latest[:stage_avgs]),
      "series_diff" => compare_series(baseline[:series], latest[:series]),
      "quota_ops_diff" => compare_quota_ops(baseline[:quota_ops], latest[:quota_ops]),
      "youtube_stats_diff" => compare_youtube_stats(baseline[:yt_stats], latest[:yt_stats]),
      "set_diffs" => compare_sets(baseline, latest),
      "insights" => build_comparative_insights(baseline, latest, kpi_deltas)
    }
  end

  private

  def extract_snapshot(report)
    timings = report.video_timings
    avg_run_ms = timings.any? ? (timings.sum { |v| v["total_duration_ms"].to_f } / timings.size).round(1) : 0.0
    avg_wait_ms = timings.any? ? (timings.sum { |v| v["total_queue_wait_ms"].to_f } / timings.size).round(1) : 0.0

    stage_avgs = {}
    DailyActivityReportService::STAGE_ORDER.each do |stage|
      vals = timings.filter_map { |v| v.dig("stages", stage, "duration_ms")&.to_f }
      stage_avgs[stage] = vals.any? ? (vals.sum / vals.size).round(1) : 0.0
    end

    lifecycle = report.lifecycle_counts
    ephem = report.ephemerality_summary
    patreon = report.patreon_summary

    {
      meta: {
        "id" => report.id,
        "title" => report.display_title,
        "report_date" => report.report_date.to_s,
        "report_kind" => report.report_kind,
        "trigger" => report.trigger,
        "status" => report.status,
        "window_started_at" => report.window_started_at.iso8601,
        "window_ended_at" => report.window_ended_at.iso8601,
        "window_hours" => ((report.window_ended_at - report.window_started_at) / 3600.0).round(1)
      },
      metrics: {
        "published_count" => report.published_count,
        "quota_spent_units" => report.quota_spent_units,
        "failed_count" => report.failed_count,
        "blocked_count" => report.blocked_count,
        "hydrated" => lifecycle["hydrated"].to_i,
        "transcribed" => lifecycle["transcribed"].to_i,
        "enriched" => lifecycle["enriched"].to_i,
        "uploaded" => lifecycle["uploaded"].to_i,
        "avg_video_duration_ms" => avg_run_ms,
        "avg_queue_wait_ms" => avg_wait_ms,
        "patreon_staged" => patreon["staged_in_window_count"].to_i,
        "retired_to_vault" => Array(ephem["retired_in_window"]).size
      },
      stage_avgs: stage_avgs,
      series: report.series_summaries,
      quota_ops: report.quota_activity["operations_breakdown"] || {},
      yt_stats: report.youtube_stats_snapshot,
      published_ids: report.published_assets.map { |a| "#{a['id']}: #{a['title']}" },
      failure_sigs: report.failures.map { |f| f["error_message"].to_s.truncate(80) }.uniq
    }
  end

  def compare_stage_latencies(base_stages, latest_stages)
    DailyActivityReportService::STAGE_ORDER.map do |stage|
      b = base_stages[stage].to_f
      l = latest_stages[stage].to_f
      delta = (l - b).round(1)
      {
        "stage" => stage,
        "baseline_ms" => b,
        "latest_ms" => l,
        "delta_ms" => delta,
        "pct_change" => b.zero? ? nil : ((delta / b) * 100.0).round(1)
      }
    end
  end

  def compare_series(base_series, latest_series)
    slugs = (base_series.keys + latest_series.keys).uniq.sort
    slugs.map do |slug|
      b = base_series[slug] || {}
      l = latest_series[slug] || {}
      b_pub = b["published_in_window"].to_i
      l_pub = l["published_in_window"].to_i
      {
        "slug" => slug,
        "series_name" => l["series_name"] || b["series_name"] || slug,
        "baseline_published" => b_pub,
        "latest_published" => l_pub,
        "delta_published" => l_pub - b_pub,
        "baseline_blocked" => b["blocked_count"].to_i,
        "latest_blocked" => l["blocked_count"].to_i,
        "delta_blocked" => l["blocked_count"].to_i - b["blocked_count"].to_i
      }
    end
  end

  def compare_quota_ops(base_ops, latest_ops)
    ops = (base_ops.keys + latest_ops.keys).uniq.sort
    ops.map do |op|
      b = base_ops[op].to_i
      l = latest_ops[op].to_i
      {
        "operation" => op,
        "baseline_units" => b,
        "latest_units" => l,
        "delta_units" => l - b
      }
    end
  end

  def compare_youtube_stats(base_stats, latest_stats)
    base_by_vid = Array(base_stats).index_by { |s| s["video_id"] }
    Array(latest_stats).filter_map do |l|
      b = base_by_vid[l["video_id"]]
      next unless b

      v_delta = l["views"].to_i - b["views"].to_i
      l_delta = l["likes"].to_i - b["likes"].to_i
      c_delta = l["comments"].to_i - b["comments"].to_i
      {
        "asset_id" => l["asset_id"],
        "title" => l["title"],
        "video_id" => l["video_id"],
        "youtube_url" => l["youtube_url"],
        "baseline_views" => b["views"].to_i,
        "latest_views" => l["views"].to_i,
        "views_delta" => v_delta,
        "likes_delta" => l_delta,
        "comments_delta" => c_delta
      }
    end.sort_by { |r| -r["views_delta"] }
  end

  def compare_sets(baseline, latest)
    {
      "published_only_in_latest" => latest[:published_ids] - baseline[:published_ids],
      "published_only_in_baseline" => baseline[:published_ids] - latest[:published_ids],
      "new_failure_signatures" => latest[:failure_sigs] - baseline[:failure_sigs],
      "resolved_failure_signatures" => baseline[:failure_sigs] - latest[:failure_sigs]
    }
  end

  def build_comparative_insights(baseline, latest, kpi_deltas)
    insights = []
    pub_delta = kpi_deltas.find { |k| k["key"] == "published_count" }
    quota_delta = kpi_deltas.find { |k| k["key"] == "quota_spent_units" }
    fail_delta = kpi_deltas.find { |k| k["key"] == "failed_count" }
    blocked_delta = kpi_deltas.find { |k| k["key"] == "blocked_count" }

    if pub_delta && pub_delta["delta"].to_f != 0
      dir = pub_delta["delta"].to_f.positive? ? "increased" : "decreased"
      insights << "Production deliveries #{dir} by #{pub_delta['delta'].abs} (#{pub_delta['baseline_value']} -> #{pub_delta['latest_value']})."
    end

    b_pub = baseline[:metrics]["published_count"].to_f
    l_pub = latest[:metrics]["published_count"].to_f
    b_q = baseline[:metrics]["quota_spent_units"].to_f
    l_q = latest[:metrics]["quota_spent_units"].to_f
    if b_pub.positive? && l_pub.positive?
      b_eff = (b_q / b_pub).round(0).to_i
      l_eff = (l_q / l_pub).round(0).to_i
      insights << "Quota efficiency changed from #{b_eff} to #{l_eff} API units per published video."
    elsif quota_delta && quota_delta["delta"].to_f != 0
      insights << "YouTube API quota spend changed by #{quota_delta['delta']} units (#{quota_delta['baseline_value']} -> #{quota_delta['latest_value']})."
    end

    if fail_delta && fail_delta["delta"].to_f < 0
      insights << "Reliability improved: failures dropped from #{fail_delta['baseline_value']} to #{fail_delta['latest_value']}."
    elsif fail_delta && fail_delta["delta"].to_f > 0
      insights << "Reliability regressed: failures rose from #{fail_delta['baseline_value']} to #{fail_delta['latest_value']}."
    end

    if blocked_delta && blocked_delta["delta"].to_f > 0
      insights << "Review backlog grew by #{blocked_delta['delta']} asset(s) (#{blocked_delta['baseline_value']} -> #{blocked_delta['latest_value']})."
    elsif blocked_delta && blocked_delta["delta"].to_f < 0
      insights << "Review backlog shrank by #{blocked_delta['delta'].abs} asset(s)."
    end

    insights << "All tracked KPIs remained steady across the compared periods." if insights.empty?
    insights
  end

  def assess_delta(delta, higher_is_better)
    return "neutral" if delta.zero? || higher_is_better.nil?

    if higher_is_better
      delta.positive? ? "improved" : "regressed"
    else
      delta.negative? ? "improved" : "regressed"
    end
  end

  def format_num(val)
    val == val.to_i ? val.to_i : val.round(1)
  end
end
