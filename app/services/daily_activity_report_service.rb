# frozen_string_literal: true

require "json"
require "fileutils"
require "time"

# DailyActivityReportService compiles and logs daily activity across media-pipeline:
# production deliveries, overnight conveyor behavior, rate limit occurrences,
# quota consumption, and failures.
#
# Governed by zero em dash standards and strict 1-item WIP limits.
class DailyActivityReportService
  TIMEZONE = "America/Chicago"

  class << self
    def generate_report(date = Date.current, window_type: :morning_cycle, force: false)
      new(date: date, window_type: window_type, force: force).generate
    end

    def backfill(days: 7, end_date: nil)
      base_date = end_date || Date.current
      reports = []
      days.to_i.downto(0) do |offset|
        target_date = base_date - offset.days
        reports << generate_report(target_date, force: true)
      end
      reports
    end

    def reports_dir
      PipelineConfigService.daily_reports_dir
    end
  end

  def initialize(date: Date.current, window_type: :morning_cycle, force: false)
    @target_date = date.is_a?(Date) ? date : Date.parse(date.to_s)
    @window_type = window_type
    @force = force
    compute_window!
  end

  def generate
    existing = DailyActivityReport.find_by(report_date: @target_date)
    return existing if existing && !@force && !today?

    published_data = collect_published_assets
    quota_data = collect_quota_and_rate_limits
    failure_data = collect_failures_and_errors
    lifecycle_data = collect_lifecycle_counts
    queue_snap = collect_queue_snapshot

    overall_status = determine_status(failure_data, quota_data)
    markdown = build_markdown_report(published_data, quota_data, failure_data, lifecycle_data, queue_snap, overall_status)

    details = {
      "target_date" => @target_date.to_s,
      "window_started_at" => @window_started_at.iso8601,
      "window_ended_at" => @window_ended_at.iso8601,
      "published_assets" => published_data,
      "failures" => failure_data,
      "quota_activity" => quota_data,
      "overnight_lifecycle_counts" => lifecycle_data,
      "queue_snapshot" => queue_snap,
      "generated_at" => Time.current.in_time_zone(TIMEZONE).iso8601
    }

    report = existing || DailyActivityReport.new(report_date: @target_date)
    report.assign_attributes(
      window_started_at: @window_started_at,
      window_ended_at: @window_ended_at,
      published_count: published_data.size,
      failed_count: failure_data.size,
      blocked_count: queue_snap["blocked"].to_i,
      quota_spent_units: quota_data["total_spent_units"].to_i,
      rate_limit_hit_at: quota_data["rate_limit_hit_at"],
      rate_limit_reason: quota_data["rate_limit_reason"],
      status: overall_status,
      summary_markdown: markdown,
      details: details
    )
    report.save!

    persist_to_disk!(report, markdown, details)
    report
  end

  private

  def today?
    @target_date == Date.current
  end

  def compute_window!
    zone = ActiveSupport::TimeZone[TIMEZONE]
    if @window_type == :calendar_day
      @window_started_at = zone.local(@target_date.year, @target_date.month, @target_date.day, 0, 0, 0)
      @window_ended_at = zone.local(@target_date.year, @target_date.month, @target_date.day, 23, 59, 59)
    else
      # Standard morning review: from 06:00 CT on (target_date - 1 day) to 06:00 CT on target_date
      prior_date = @target_date - 1.day
      @window_started_at = zone.local(prior_date.year, prior_date.month, prior_date.day, 6, 0, 0)
      @window_ended_at = zone.local(@target_date.year, @target_date.month, @target_date.day, 6, 0, 0)
      # If generating for today during morning hours, clamp window_ended_at to current time
      @window_ended_at = Time.current.in_time_zone(zone) if today? && Time.current.in_time_zone(zone) > @window_started_at && Time.current.in_time_zone(zone) < @window_ended_at
    end
  end

  def collect_published_assets
    items = {}

    MediaAssetEvent.includes(media_asset: :media_target)
                   .where(event_type: "completed")
                   .where(created_at: @window_started_at.utc..@window_ended_at.utc)
                   .order(:created_at)
                   .each do |ev|
      asset = ev.media_asset
      next unless asset

      published_ct = ev.created_at.in_time_zone(TIMEZONE)
      items[asset.id] = build_published_asset_payload(asset, published_ct)
    end

    MediaAsset.includes(:media_target)
              .where(status: :processed)
              .where(published_at: @window_started_at.utc..@window_ended_at.utc)
              .order(:published_at)
              .each do |asset|
      published_ct = asset.published_at.in_time_zone(TIMEZONE)
      items[asset.id] ||= build_published_asset_payload(asset, published_ct)
    end

    items.values
  end

  def build_published_asset_payload(asset, published_ct)
    {
      "id" => asset.id,
      "filename" => asset.filename,
      "title" => asset.title.presence || asset.filename,
      "target_slug" => asset.media_target&.slug || "unknown",
      "target_name" => asset.media_target&.series_name || "Unknown Series",
      "video_id" => asset.video_id,
      "youtube_url" => asset.video_id.present? ? "https://youtu.be/#{asset.video_id}" : nil,
      "published_at" => published_ct.iso8601,
      "time_display" => published_ct.strftime("%I:%M %p CT"),
      "duration_seconds" => asset.duration_seconds
    }
  end

  def collect_quota_and_rate_limits
    log_entries = YoutubeRequestLoggerService.read_entries(
      limit: 1000,
      days: 3
    ).select do |e|
      ts = Time.parse(e["timestamp"]) rescue nil
      ts && ts >= @window_started_at.utc && ts <= @window_ended_at.utc
    end

    spent_units = log_entries.sum { |e| e["quota_cost"].to_i }
    by_operation = Hash.new(0)
    log_entries.each { |e| by_operation[e["operation"]] += e["quota_cost"].to_i if e["quota_cost"].to_i.positive? }

    # Fallback check against ledger for target_date if log was clean
    if spent_units.zero?
      ledger = File.exist?(YoutubeQuotaService.ledger_file) ? (JSON.parse(File.read(YoutubeQuotaService.ledger_file)) rescue {}) : {}
      date_key = @target_date.strftime("%Y-%m-%d")
      spent_units = ledger[date_key].to_i if ledger[date_key].to_i.positive?
    end

    # Detect Rate Limit / 403 quota exhaustion events
    rate_limit_entries = log_entries.select do |e|
      e["status_code"].to_i == 403 || e["error"].to_s =~ /quota|exceeded/i
    end

    rate_limit_hit_at = nil
    rate_limit_reason = nil
    first_403 = rate_limit_entries.first

    if first_403
      ts = Time.parse(first_403["timestamp"]).in_time_zone(TIMEZONE) rescue nil
      rate_limit_hit_at = ts
      raw_reason = first_403["error"].to_s
      rate_limit_reason = if raw_reason =~ /quotaExceeded|exceeded your.*quota/i
                            "YouTube API daily quota exceeded (HTTP 403 quotaExceeded)"
      elsif raw_reason.present?
                            raw_reason.gsub(/\s+/, " ").strip.truncate(140)
      else
                            "YouTube API quota exceeded (HTTP 403)"
      end
    end

    next_reset = @target_date.in_time_zone(TIMEZONE).change(hour: 2, min: 0, sec: 0)
    next_reset += 1.day if next_reset < @window_started_at

    {
      "total_spent_units" => spent_units,
      "daily_budget" => YoutubeQuotaService.daily_budget,
      "rate_limit_hit_at" => rate_limit_hit_at,
      "rate_limit_time_display" => rate_limit_hit_at&.strftime("%I:%M:%S %p CT"),
      "rate_limit_reason" => rate_limit_reason,
      "rate_limit_count" => rate_limit_entries.size,
      "operations_breakdown" => by_operation,
      "reset_time_display" => "02:00 AM CT (00:00 PT)"
    }
  end

  def collect_failures_and_errors
    failures = []

    # Asset transitions into failed or blocked
    events = MediaAssetEvent.includes(media_asset: :media_target)
                            .where(event_type: %w[failed blocked], created_at: @window_started_at.utc..@window_ended_at.utc)
                            .order(:created_at)

    events.each do |ev|
      asset = ev.media_asset
      next unless asset

      err = asset.error_message.presence || ev.details&.dig("error").presence || "Workflow halted"
      failures << {
        "asset_id" => asset.id,
        "filename" => asset.filename,
        "target_slug" => asset.media_target&.slug,
        "event_type" => ev.event_type,
        "from_status" => ev.from_status,
        "to_status" => ev.to_status,
        "error_message" => err,
        "timestamp" => ev.created_at.in_time_zone(TIMEZONE).iso8601,
        "time_display" => ev.created_at.in_time_zone(TIMEZONE).strftime("%I:%M %p CT")
      }
    end

    # SolidQueue background execution errors
    if defined?(SolidQueue::FailedExecution)
      SolidQueue::FailedExecution.where(created_at: @window_started_at.utc..@window_ended_at.utc).each do |fe|
        job = fe.job
        failures << {
          "job_id" => job.id,
          "job_class" => job.class_name,
          "queue_name" => job.queue_name,
          "error_message" => fe.error&.dig("message") || "Solid Queue execution error",
          "timestamp" => fe.created_at.in_time_zone(TIMEZONE).iso8601,
          "time_display" => fe.created_at.in_time_zone(TIMEZONE).strftime("%I:%M %p CT")
        }
      end
    end

    failures
  end

  def collect_lifecycle_counts
    events = MediaAssetEvent.where(created_at: @window_started_at.utc..@window_ended_at.utc)
    {
      "ingested" => events.where(event_type: "enqueued_from_staged").count,
      "hydrated" => events.where(event_type: "hydration_completed").count,
      "transcribed" => events.where(event_type: "transcription_completed").count,
      "enriched" => events.where(event_type: "enrichment_completed").count,
      "uploaded" => events.where(event_type: "uploaded_to_youtube").count,
      "captions" => events.where(event_type: "captions_uploaded").count
    }
  end

  def collect_queue_snapshot
    queues = PipelineStatusService.payload[:queues] || {}
    {
      "staged" => queues[:staged] || 0,
      "hydrating" => queues[:hydrating] || 0,
      "pending" => queues[:pending] || 0,
      "processing" => queues[:processing] || 0,
      "enriched" => queues[:enriched] || 0,
      "publishing" => queues[:publishing] || 0,
      "blocked" => queues[:blocked] || 0,
      "failed" => queues[:failed] || 0,
      "processed" => queues[:processed] || 0
    }
  end

  def determine_status(failures, quota_data)
    if failures.any?
      "attention_needed"
    elsif quota_data["rate_limit_hit_at"].present? || quota_data["total_spent_units"].to_i >= quota_data["daily_budget"].to_i
      "quota_exhausted"
    else
      "nominal"
    end
  end

  def build_markdown_report(published, quota, failures, lifecycle, queue_snap, status)
    status_label = case status
    when "nominal" then "NOMINAL: ALL SYSTEMS HEALTHY"
    when "quota_exhausted" then "QUOTA EXHAUSTED: PUBLISHING DEFERRED TO RESET"
    else "ATTENTION NEEDED: FAILURES RECORDED"
    end

    window_str = "#{@window_started_at.strftime('%b %d, %Y, %I:%M %p CT')} to #{@window_ended_at.strftime('%b %d, %Y, %I:%M %p CT')}"

    lines = []
    lines << "# Daily Activity Report: #{@target_date.strftime('%A, %B %d, %Y')}"
    lines << "**Observation Window**: #{window_str}"
    lines << "**Overall Status**: #{status_label}"
    lines << ""

    lines << "## Executive KPI Summary"
    lines << "- **Production Deliveries**: #{published.size} episodes published to YouTube"
    lines << "- **Quota Consumed**: #{quota['total_spent_units']} / #{quota['daily_budget']} units"
    if quota["rate_limit_hit_at"]
      lines << "- **Rate Limit Event**: Hit at #{quota['rate_limit_time_display']} (#{quota['rate_limit_reason']})"
      lines << "- **Quota Cooldown**: Publishing deferred until #{quota['reset_time_display']}"
    else
      lines << "- **Rate Limit Event**: None (Quota headroom maintained throughout window)"
    end
    lines << "- **Issues / Failures**: #{failures.size} recorded"
    lines << "- **Queue State**: #{queue_snap['staged']} staged, #{queue_snap['pending']} pending, #{queue_snap['processing']} proc, #{queue_snap['enriched']} enriched, #{queue_snap['blocked']} blocked, #{queue_snap['failed']} failed, #{queue_snap['processed']} done"
    lines << ""

    lines << "## 🎬 Production Deliveries (#{published.size})"
    if published.empty?
      lines << "_No episodes were published to production during this window._"
    else
      lines << "| Time | Series | Title | YouTube Video | Duration |"
      lines << "|---|---|---|---|---|"
      published.each do |p|
        dur_min = p["duration_seconds"].to_f > 0 ? "#{format('%.1f', p['duration_seconds'] / 60.0)}m" : "-"
        yt_link = p["youtube_url"] ? "[#{p['video_id']}](#{p['youtube_url']})" : "-"
        safe_title = p["title"].to_s.gsub("|", "\\|")
        safe_target = p["target_name"].to_s.gsub("|", "\\|")
        lines << "| #{p['time_display']} | #{safe_target} | #{safe_title} | #{yt_link} | #{dur_min} |"
      end
    end
    lines << ""

    lines << "## ⏱️ Quota & Rate Limit Diagnostics"
    lines << "- **Total Units Spent**: #{quota['total_spent_units']} units"
    if quota["operations_breakdown"].any?
      lines << "- **Operation Breakdown**:"
      quota["operations_breakdown"].each do |op, units|
        lines << "  - `#{op}`: #{units} units"
      end
    end
    if quota["rate_limit_hit_at"]
      lines << "- **Rate Limit Timestamp**: #{quota['rate_limit_time_display']}"
      lines << "- **Reason**: #{quota['rate_limit_reason']}"
      lines << "- **Automatic Recovery**: Solid Queue publish dispatcher respects cooldown until #{quota['reset_time_display']}"
    else
      lines << "- **Status**: No 403 quota exhaustion errors detected."
    end
    lines << ""

    lines << "## ⚠️ Issues, Failures & Blocked Work (#{failures.size})"
    if failures.empty?
      lines << "_Zero failures or unhandled job exceptions during this window._"
    else
      lines << "| Time | Asset / Job | Stage | Error Diagnostics |"
      lines << "|---|---|---|---|"
      failures.each do |f|
        id_str = f["asset_id"] ? "Asset ##{f['asset_id']} (#{f['filename']})" : "Job #{f['job_class']} (##{f['job_id']})"
        stage_str = f["to_status"] || f["queue_name"] || "failed"
        safe_id = id_str.to_s.gsub("|", "\\|")
        safe_stage = stage_str.to_s.gsub("|", "\\|")
        safe_err = f["error_message"].to_s.gsub("|", "\\|").gsub(/\s+/, " ").truncate(90)
        lines << "| #{f['time_display']} | #{safe_id} | #{safe_stage} | #{safe_err} |"
      end
    end
    lines << ""

    lines << "## ⚙️ Overnight Conveyor Throughput"
    lines << "- **Ingested & Enqueued from Staged**: #{lifecycle['ingested']}"
    lines << "- **Verified & Hydrated**: #{lifecycle['hydrated']}"
    lines << "- **Neural Speech-to-Text Transcriptions**: #{lifecycle['transcribed']}"
    lines << "- **Curated & Enriched**: #{lifecycle['enriched']}"
    lines << "- **YouTube Video Uploads**: #{lifecycle['uploaded']}"
    lines << "- **Captions Uploaded**: #{lifecycle['captions']}"
    lines << ""

    lines.join("\n")
  end

  def persist_to_disk!(report, markdown, details)
    dir = self.class.reports_dir
    FileUtils.mkdir_p(dir)

    md_file = File.join(dir, "report-#{@target_date}.md")
    json_file = File.join(dir, "report-#{@target_date}.json")

    File.write(md_file, markdown)
    File.write(json_file, JSON.pretty_generate(details))
  rescue StandardError => e
    Rails.logger.warn("[DailyActivityReportService] Failed to persist report to disk: #{e.message}") if defined?(Rails)
  end
end
