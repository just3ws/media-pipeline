# frozen_string_literal: true

require "json"
require "fileutils"
require "time"

# DailyActivityReportService compiles and persists deterministic operational reports
# across media-pipeline: per-video stage timings, YouTube channel/playlist/ephemerality
# state, Patreon staged handoffs, SLOs, host health, and rule-based insights.
#
# Governed by zero em dash standards and deterministic, zero-AI-dependency reporting.
class DailyActivityReportService
  TIMEZONE = "America/Chicago"
  SCHEMA_VERSION = 2
  STAGE_ORDER = %w[intake hydration processing enrichment publish post_publish].freeze

  class << self
    def generate_report(date = Date.current, window_type: :morning_cycle, force: false, trigger: "scheduled", fetch_youtube_stats: false)
      new(date: date, window_type: window_type, force: force, trigger: trigger, fetch_youtube_stats: fetch_youtube_stats).generate
    end

    def generate_range(started_at:, ended_at: Time.current, title: nil, trigger: "on_demand", persist: true, series_slug: nil)
      new(
        date: ended_at.in_time_zone(TIMEZONE).to_date,
        window_type: :custom,
        window_started_at: started_at,
        window_ended_at: ended_at,
        report_kind: "on_demand",
        trigger: trigger,
        title: title,
        series_slug: series_slug.presence,
        persist: persist,
        force: true
      ).generate
    end

    def generate_since_last(ended_at: Time.current, trigger: "on_demand", persist: true)
      last_report = DailyActivityReport.recent_first.first
      started_at = last_report&.window_ended_at || (ended_at - 24.hours)
      started_at = ended_at - 24.hours if started_at >= ended_at

      generate_range(
        started_at: started_at,
        ended_at: ended_at,
        title: "Since Last Report (#{started_at.in_time_zone(TIMEZONE).strftime('%b %d %H:%M')} - #{ended_at.in_time_zone(TIMEZONE).strftime('%b %d %H:%M CT')})",
        trigger: trigger,
        persist: persist
      )
    end

    def ensure_current!(now: Time.current)
      zone = ActiveSupport::TimeZone[TIMEZONE]
      now_ct = now.in_time_zone(zone)
      today_ct = now_ct.to_date
      cutoff_today = zone.local(today_ct.year, today_ct.month, today_ct.day, 6, 0, 0)
      target_date = now_ct >= cutoff_today ? today_ct : (today_ct - 1.day)

      return DailyActivityReport.daily.find_by(report_date: target_date) if DailyActivityReport.daily.exists?(report_date: target_date)

      generate_report(target_date, trigger: "catch_up")
    end

    def backfill(days: 7, end_date: nil)
      base_date = end_date || Date.current
      reports = []
      days.to_i.downto(0) do |offset|
        target_date = base_date - offset.days
        reports << generate_report(target_date, force: true, trigger: "backfill")
      end
      reports
    end

    def reports_dir
      PipelineConfigService.daily_reports_dir
    end
  end

  def initialize(date: Date.current, window_type: :morning_cycle, force: false, report_kind: "daily",
                 trigger: "scheduled", title: nil, series_slug: nil, window_started_at: nil,
                 window_ended_at: nil, persist: true, fetch_youtube_stats: false)
    @target_date = date.is_a?(Date) ? date : Date.parse(date.to_s)
    @window_type = window_type
    @force = force
    @report_kind = report_kind
    @trigger = trigger
    @title = title
    @series_slug = series_slug.presence
    @persist = persist
    @fetch_youtube_stats = fetch_youtube_stats
    @custom_started_at = window_started_at
    @custom_ended_at = window_ended_at
    compute_window!
  end

  def generate
    if @report_kind == "daily"
      existing = DailyActivityReport.daily.find_by(report_date: @target_date)
      return existing if existing && !@force && !today?
    end

    published_data = collect_published_assets
    quota_data = collect_quota_and_rate_limits
    failure_data = collect_failures_and_errors
    lifecycle_data = collect_lifecycle_counts
    queue_snap = collect_queue_snapshot
    video_timings = collect_video_timings
    series_summaries = collect_series_summaries(published_data)
    ephemerality_summary = collect_ephemerality_summary
    patreon_summary = collect_patreon_summary
    hold_summary = collect_hold_summary
    blockage_analysis = BlockageReportService.new.call(statuses: %w[blocked failed enriched])
    slo_summary = collect_slo_summary
    host_health = collect_host_health(failure_data)
    baseline_7d = collect_baseline_7d
    error_clusters = collect_error_clusters
    youtube_stats_snapshot = collect_youtube_stats_snapshot
    datalake_summary = collect_datalake_summary
    downstream_sync = collect_downstream_sync_summary
    ahoy_summary = collect_ahoy_summary
    attention_ledger = collect_attention_ledger(failure_data, hold_summary, video_timings)

    overall_status = determine_status(failure_data, quota_data, slo_summary, host_health)
    findings = collect_deterministic_findings(
      published_data: published_data,
      quota_data: quota_data,
      failure_data: failure_data,
      lifecycle_data: lifecycle_data,
      video_timings: video_timings,
      ephemerality_summary: ephemerality_summary,
      patreon_summary: patreon_summary,
      hold_summary: hold_summary,
      slo_summary: slo_summary,
      host_health: host_health,
      baseline_7d: baseline_7d,
      datalake_summary: datalake_summary
    )

    details = {
      "schema_version" => SCHEMA_VERSION,
      "report_kind" => @report_kind,
      "trigger" => @trigger,
      "series_slug" => @series_slug,
      "target_date" => @target_date.to_s,
      "window_started_at" => @window_started_at.iso8601,
      "window_ended_at" => @window_ended_at.iso8601,
      "published_assets" => published_data,
      "failures" => failure_data,
      "quota_activity" => quota_data,
      "overnight_lifecycle_counts" => lifecycle_data,
      "queue_snapshot" => queue_snap,
      "video_timings" => video_timings,
      "series_summaries" => series_summaries,
      "ephemerality_summary" => ephemerality_summary,
      "patreon_summary" => patreon_summary,
      "hold_summary" => hold_summary,
      "blockage_analysis" => blockage_analysis,
      "slo_summary" => slo_summary,
      "host_health" => host_health,
      "baseline_7d" => baseline_7d,
      "youtube_stats_snapshot" => youtube_stats_snapshot,
      "datalake_summary" => datalake_summary,
      "downstream_sync" => downstream_sync,
      "ahoy_summary" => ahoy_summary,
      "error_clusters" => error_clusters,
      "attention_ledger" => attention_ledger,
      "deterministic_findings" => findings,
      "generated_at" => Time.current.in_time_zone(TIMEZONE).iso8601
    }

    markdown = build_markdown_report(details, overall_status)

    report = if @report_kind == "daily"
               existing || DailyActivityReport.new(report_date: @target_date, report_kind: "daily")
    else
               DailyActivityReport.new(report_date: @target_date, report_kind: "on_demand")
    end

    report.assign_attributes(
      report_kind: @report_kind,
      trigger: @trigger,
      title: @title || default_title,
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

    @persist ? save_report(report, markdown, details) : report
  end

  private

  def save_report(report, markdown, details)
    saved = save_report_record(report)
    persist_to_disk!(report, markdown, details) if saved.equal?(report)
    saved
  end

  def save_report_record(report)
    report.save!
    report
  rescue ActiveRecord::RecordInvalid => error
    raise unless report.daily? && report.new_record? && error.record.errors.details.keys == [:report_date] &&
      error.record.errors.of_kind?(:report_date, :taken)

    DailyActivityReport.daily.find_by(report_date: report.report_date) || raise
  rescue ActiveRecord::RecordNotUnique
    raise unless report.daily? && report.new_record?

    DailyActivityReport.daily.find_by(report_date: report.report_date) || raise
  end

  def today?
    @target_date == Date.current
  end

  def default_title
    series_suffix = @series_slug.present? ? " [#{@series_slug}]" : ""
    if @report_kind == "daily"
      "Daily Activity Report: #{@target_date.strftime('%A, %B %d, %Y')}#{series_suffix}"
    else
      "On-Demand Report (#{@window_started_at.strftime('%b %d %H:%M')} - #{@window_ended_at.strftime('%b %d %H:%M CT')})#{series_suffix}"
    end
  end

  def compute_window!
    zone = ActiveSupport::TimeZone[TIMEZONE]
    if @window_type == :custom && @custom_started_at && @custom_ended_at
      @window_started_at = @custom_started_at.in_time_zone(zone)
      @window_ended_at = @custom_ended_at.in_time_zone(zone)
    elsif @window_type == :calendar_day
      @window_started_at = zone.local(@target_date.year, @target_date.month, @target_date.day, 0, 0, 0)
      @window_ended_at = zone.local(@target_date.year, @target_date.month, @target_date.day, 23, 59, 59)
    else
      prior_date = @target_date - 1.day
      @window_started_at = zone.local(prior_date.year, prior_date.month, prior_date.day, 6, 0, 0)
      @window_ended_at = zone.local(@target_date.year, @target_date.month, @target_date.day, 6, 0, 0)
      now_ct = Time.current.in_time_zone(zone)
      @window_ended_at = now_ct if today? && now_ct > @window_started_at && now_ct < @window_ended_at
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
      next if asset.media_target&.test_only?
      next if @series_slug.present? && asset.media_target&.slug != @series_slug

      published_ct = ev.created_at.in_time_zone(TIMEZONE)
      items[asset.id] = build_published_asset_payload(asset, published_ct)
    end

    MediaAsset.includes(:media_target)
              .where(status: :processed)
              .where(published_at: @window_started_at.utc..@window_ended_at.utc)
              .order(:published_at)
              .each do |asset|
      next if asset.media_target&.test_only?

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
      "channel_handle" => asset.media_target&.channel_handle,
      "playlist_id" => asset.youtube_playlist_id.presence || asset.media_target&.playlist_id,
      "video_id" => asset.video_id,
      "youtube_url" => asset.video_id.present? ? "https://youtu.be/#{asset.video_id}" : nil,
      "cockpit_path" => "/media_assets/#{asset.id}",
      "privacy" => asset.privacy,
      "evergreen" => asset.evergreen?,
      "sync_state" => asset.sync_state,
      "published_at" => published_ct.iso8601,
      "time_display" => published_ct.strftime("%I:%M %p CT"),
      "duration_seconds" => asset.duration_seconds
    }
  end

  def collect_video_timings
    runs = PanoramicRun.includes(:panoramic_observations, media_asset: :media_target)
                       .where(run_class: "operational")
                       .where("started_at BETWEEN ? AND ? OR completed_at BETWEEN ? AND ?",
                              @window_started_at.utc, @window_ended_at.utc,
                              @window_started_at.utc, @window_ended_at.utc)
                       .order(started_at: :desc)
                       .limit(100)

    runs.filter_map do |run|
      asset = run.media_asset
      next unless asset
      next if asset.media_target&.test_only?
      next if @series_slug.present? && asset.media_target&.slug != @series_slug

      observations = run.panoramic_observations.sort_by(&:observed_at)
      stages = {}
      STAGE_ORDER.each do |stage_name|
        stage_obs = observations.select { |o| o.stage == stage_name }
        next if stage_obs.empty?

        dur_ms = stage_obs.sum { |o| o.duration_ms.to_f }
        wait_ms = stage_obs.sum { |o| o.queue_wait_ms.to_f }
        last_outcome = stage_obs.last&.outcome
        stages[stage_name] = {
          "duration_ms" => dur_ms.round(1),
          "queue_wait_ms" => wait_ms.round(1),
          "outcome" => last_outcome
        }
      end

      total_wait_ms = observations.sum { |o| o.queue_wait_ms.to_f }.round(1)
      total_dur_ms = if run.path_duration_ms.present?
                       run.path_duration_ms.to_f.round(1)
      else
                       stages.values.sum { |s| s["duration_ms"].to_f }.round(1)
      end

      {
        "asset_id" => asset.id,
        "filename" => asset.filename,
        "title" => asset.title.presence || asset.filename,
        "target_slug" => asset.media_target&.slug,
        "target_name" => asset.media_target&.series_name,
        "status" => asset.status,
        "video_id" => asset.video_id,
        "youtube_url" => asset.video_id.present? ? "https://youtu.be/#{asset.video_id}" : nil,
        "cockpit_path" => "/media_assets/#{asset.id}",
        "panoramic_run_id" => run.id,
        "panoramic_path" => "/panoramic/#{run.id}",
        "run_status" => run.status,
        "total_duration_ms" => total_dur_ms,
        "total_queue_wait_ms" => total_wait_ms,
        "stages" => stages
      }
    end
  end

  def collect_series_summaries(published_data)
    pub_by_slug = published_data.group_by { |p| p["target_slug"] }
    updated_events = MediaAssetEvent.joins(media_asset: :media_target)
                                    .where(created_at: @window_started_at.utc..@window_ended_at.utc)
                                    .where(event_type: %w[metadata_updated privacy_updated captions_uploaded sync_verified])
                                    .group("media_targets.slug")
                                    .count

    targets = MediaTarget.where(test_only: false)
    targets = targets.where(slug: @series_slug) if @series_slug.present?
    targets.order(:series_name).each_with_object({}) do |target, map|
      assets = target.media_assets
      map[target.slug] = {
        "series_name" => target.series_name,
        "channel_handle" => target.channel_handle,
        "playlist_id" => target.playlist_id,
        "vault_playlist_id" => target.vault_playlist_id,
        "ephemerality_enabled" => target.ephemerality_enabled?,
        "published_in_window" => (pub_by_slug[target.slug] || []).size,
        "metadata_updates_in_window" => updated_events[target.slug] || 0,
        "active_public_count" => assets.where(status: :processed, privacy: "public").count,
        "evergreen_count" => assets.where(evergreen: true).count,
        "blocked_count" => assets.where(status: :blocked).count,
        "failed_count" => assets.where(status: :failed).count,
        "total_processed" => assets.where(status: :processed).count,
        "sync_drift_count" => assets.where(status: :processed).where.not(sync_state: "synced").count
      }
    end
  end

  def collect_ephemerality_summary
    window = @window_started_at.utc..@window_ended_at.utc

    retired_events = MediaAssetEvent.includes(media_asset: :media_target)
                                    .where(event_type: "ephemerality_retired", created_at: window)
                                    .order(:created_at)
                                    .filter_map do |ev|
      asset = ev.media_asset
      next unless asset

      {
        "asset_id" => asset.id,
        "title" => asset.title.presence || asset.filename,
        "video_id" => asset.video_id,
        "youtube_url" => asset.video_id.present? ? "https://youtu.be/#{asset.video_id}" : nil,
        "cockpit_path" => "/media_assets/#{asset.id}",
        "target_slug" => asset.media_target&.slug,
        "vault_playlist_id" => ev.details&.dig("vault_playlist_id") || asset.media_target&.vault_playlist_id,
        "retired_at" => ev.created_at.in_time_zone(TIMEZONE).iso8601
      }
    end

    evergreen_restored = MediaAssetEvent.includes(media_asset: :media_target)
                                        .where(event_type: %w[evergreen_restored evergreen_pinned], created_at: window)
                                        .order(:created_at)
                                        .filter_map do |ev|
      asset = ev.media_asset
      next unless asset

      {
        "asset_id" => asset.id,
        "title" => asset.title.presence || asset.filename,
        "video_id" => asset.video_id,
        "youtube_url" => asset.video_id.present? ? "https://youtu.be/#{asset.video_id}" : nil,
        "cockpit_path" => "/media_assets/#{asset.id}",
        "target_slug" => asset.media_target&.slug
      }
    end

    evergreen_active = MediaAsset.includes(:media_target).where(evergreen: true).map do |asset|
      {
        "asset_id" => asset.id,
        "title" => asset.title.presence || asset.filename,
        "video_id" => asset.video_id,
        "youtube_url" => asset.video_id.present? ? "https://youtu.be/#{asset.video_id}" : nil,
        "cockpit_path" => "/media_assets/#{asset.id}",
        "target_slug" => asset.media_target&.slug
      }
    end

    next_expirations = compute_next_expirations

    {
      "window_days" => EphemeralityService::WINDOW_DAYS,
      "carry_tail_count" => EphemeralityService::CARRY_TAIL_COUNT,
      "retired_in_window" => retired_events,
      "evergreen_restored_in_window" => evergreen_restored,
      "evergreen_active" => evergreen_active,
      "evergreen_pending_sync_count" => MediaAsset.where(evergreen_requested: true, evergreen: false).count,
      "evergreen_candidates_count" => MediaAsset.where(evergreen_candidate: true, evergreen: false).count,
      "next_expirations" => next_expirations
    }
  end

  def compute_next_expirations
    now_ct = Time.current.in_time_zone(TIMEZONE)
    expirations = []

    MediaTarget.where(ephemerality_enabled: true, test_only: false).find_each do |target|
      public_assets = target.media_assets
                            .where(status: :processed, privacy: "public", evergreen: false, evergreen_requested: false)
                            .where.not(video_id: [nil, ""])
                            .order(Arel.sql("COALESCE(media_assets.published_at, media_assets.created_at) DESC"))
                            .to_a

      public_assets.each_with_index do |asset, idx|
        anchor_time = (asset.published_at || asset.created_at).in_time_zone(TIMEZONE)
        expires_at = anchor_time + EphemeralityService::WINDOW_DAYS.days
        hours_remaining = ((expires_at - now_ct) / 3600.0).round(1)
        reason = if idx >= EphemeralityService::CARRY_TAIL_COUNT
                   "exceeds_carry_tail (#{idx + 1}/#{EphemeralityService::CARRY_TAIL_COUNT})"
        elsif hours_remaining <= 0
                   "window_expired"
        else
                   "within_horizon"
        end

        expirations << {
          "asset_id" => asset.id,
          "title" => asset.title.presence || asset.filename,
          "target_slug" => target.slug,
          "video_id" => asset.video_id,
          "youtube_url" => "https://youtu.be/#{asset.video_id}",
          "cockpit_path" => "/media_assets/#{asset.id}",
          "published_at" => anchor_time.iso8601,
          "expires_at" => expires_at.iso8601,
          "hours_remaining" => hours_remaining,
          "status_reason" => reason
        }
      end
    end

    expirations.sort_by { |e| e["hours_remaining"] }
  end

  def collect_patreon_summary
    posts_dir = PatreonCompanionPostService::LOCAL_POSTS_DIR
    staged_in_window = []
    awaiting_manual = []
    published_manually_count = 0
    stale_unposted_count = 0
    stale_cutoff = @window_ended_at.utc - 7.days

    if Dir.exist?(posts_dir)
      Dir.glob(File.join(posts_dir, "*.json")).sort.each do |path|
        data = JSON.parse(File.read(path)) rescue nil
        next unless data.is_a?(Hash)

        created_ts = begin
          Time.parse(data["created_at"].to_s)
        rescue ArgumentError
          File.mtime(path)
        end

        entry = {
          "title" => data["title"],
          "slug" => data["slug"],
          "file_name" => File.basename(path),
          "series" => data["series"],
          "status" => data["publication_status"] || data["status"] || "awaiting_manual_publish",
          "audience_recommendation" => data["audience_recommendation"],
          "video_id" => data["video_id"],
          "video_url" => data["video_url"],
          "created_at" => created_ts.in_time_zone(TIMEZONE).iso8601,
          "file_path" => path
        }

        staged_in_window << entry if created_ts.utc >= @window_started_at.utc && created_ts.utc <= @window_ended_at.utc
        if entry["status"] == "published_manually" || entry["status"] == "published"
          published_manually_count += 1
        elsif entry["status"] == "awaiting_manual_publish" || entry["status"] == "staged"
          awaiting_manual << entry
          stale_unposted_count += 1 if created_ts.utc < stale_cutoff
        end
      end
    end

    {
      "posts_dir" => posts_dir,
      "staged_in_window_count" => staged_in_window.size,
      "staged_in_window" => staged_in_window,
      "awaiting_manual_publish_count" => awaiting_manual.size,
      "stale_unposted_count" => stale_unposted_count,
      "published_manually_count" => published_manually_count,
      "awaiting_manual_publish" => awaiting_manual.first(15)
    }
  end

  def collect_hold_summary
    report = BlockageReportService.new.call(statuses: ["blocked"])
    items = report[:items].map do |item|
      item.transform_keys(&:to_s).merge(
        "category" => item[:reason_code].upcase,
        "recommended_action" => item[:remediation_steps].join(" ")
      )
    end.sort_by { |item| -item["age_hours"].to_f }
    counts = items.group_by { |item| item["category"] }.transform_values(&:size)

    {
      "total" => items.size,
      "by_category" => counts,
      "oldest_hold_hours" => items.first&.dig("age_hours") || 0.0,
      "top_aged_holds" => items.first(15),
      "self_resolves_count" => report[:self_resolves_count],
      "operator_action_count" => report[:operator_action_count]
    }
  end

  def recommend_hold_action(asset, category, word_count, has_gps, has_upload_session)
    case category
    when "DUPLICATE_CONFLICT"
      if has_upload_session
        "Resolve YouTube upload session on asset page before marking duplicate"
      else
        "Inspect duplicate candidate and link canonical asset (bin/mp inventory inspect #{asset.id})"
      end
    when "TITLE_REVIEW"
      if asset.duration_seconds.to_f > 0 && asset.duration_seconds.to_f < 15.0 && word_count < 25
        "Likely accidental fragment (#{asset.duration_seconds.round(1)}s, #{word_count}w): cancel or publish as short"
      elsif word_count >= 40
        "Disambiguate title from existing series video and approve title review"
      else
        "Review transcript (#{word_count}w) and set manual title or cancel fragment"
      end
    when "EDITORIAL_REVIEW"
      gps_note = has_gps ? "GPS present (verify location sensitivity)" : "No GPS"
      "Complete editorial review (#{gps_note}; #{asset.mindfulness_flag? ? 'mindfulness tone flagged' : 'tone nominal'})"
    else
      "Inspect hold reason in Cockpit"
    end
  end

  def collect_slo_summary
    evals = PanoramicSloEvaluation.where(window_ended_at: @window_started_at.utc..@window_ended_at.utc)
    by_state = evals.group(:state).count
    non_healthy = evals.where.not(state: "healthy").order(window_ended_at: :desc).limit(10).map do |ev|
      {
        "policy_id" => ev.policy_id,
        "state" => ev.state,
        "observed_value" => ev.observed_value&.to_f,
        "target_value" => ev.target_value&.to_f,
        "sample_count" => ev.sample_count
      }
    end

    {
      "total_evaluations" => evals.count,
      "healthy" => by_state["healthy"] || 0,
      "warning" => by_state["warning"] || 0,
      "breached" => by_state["breached"] || 0,
      "non_healthy_policies" => non_healthy
    }
  end

  def collect_host_health(failure_data)
    free_gb = begin
      out = IO.popen(["df", "-Pk", Rails.root.to_s], &:read)
      avail_kb = out.lines[1]&.split&.at(3).to_i
      (avail_kb / 1_048_576.0).round(1)
    rescue StandardError
      nil
    end

    backup_age_hours = begin
      pattern = DatabaseBackupService::BACKUP_DIR.join("#{Rails.env}_*.{sql,sqlite3}.gz")
      latest_path = Dir.glob(pattern.to_s).max_by { |p| File.mtime(p) }
      latest_path ? ((Time.current - File.mtime(latest_path)) / 3600.0).round(1) : nil
    rescue StandardError
      nil
    end

    worker_prunes = failure_data.count { |f| f["error_message"].to_s.include?("pruned") }

    {
      "free_disk_gb" => free_gb,
      "newest_backup_age_hours" => backup_age_hours,
      "worker_pruned_count" => worker_prunes
    }
  end

  def collect_baseline_7d
    prior = DailyActivityReport.daily
                               .where(report_date: (@target_date - 7.days)...@target_date)
    count = prior.count
    return { "report_count" => 0, "avg_published" => 0.0, "avg_quota_spent" => 0.0, "avg_failures" => 0.0 } if count.zero?

    {
      "report_count" => count,
      "avg_published" => (prior.sum(:published_count).to_f / count).round(2),
      "avg_quota_spent" => (prior.sum(:quota_spent_units).to_f / count).round(1),
      "avg_failures" => (prior.sum(:failed_count).to_f / count).round(2)
    }
  end

  def collect_quota_and_rate_limits
    days_span = [((@window_ended_at - @window_started_at) / 86_400.0).ceil + 1, 3].max
    log_entries = YoutubeRequestLoggerService.read_entries(
      limit: 2000,
      days: [days_span, 90].min
    ).select do |e|
      ts = Time.parse(e["timestamp"]) rescue nil
      ts && ts >= @window_started_at.utc && ts <= @window_ended_at.utc
    end

    spent_units = log_entries.sum { |e| e["quota_cost"].to_i }
    by_operation = Hash.new(0)
    log_entries.each { |e| by_operation[e["operation"]] += e["quota_cost"].to_i if e["quota_cost"].to_i.positive? }

    if spent_units.zero? && @report_kind == "daily"
      ledger = File.exist?(YoutubeQuotaService.ledger_file) ? (JSON.parse(File.read(YoutubeQuotaService.ledger_file)) rescue {}) : {}
      date_key = @target_date.strftime("%Y-%m-%d")
      spent_units = ledger[date_key].to_i if ledger[date_key].to_i.positive?
    end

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

    {
      "total_spent_units" => spent_units,
      "daily_budget" => YoutubeQuotaService.daily_budget,
      "utilization_pct" => YoutubeQuotaService.daily_budget.positive? ? ((spent_units.to_f / YoutubeQuotaService.daily_budget) * 100.0).round(1) : 0.0,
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
        "cockpit_path" => "/media_assets/#{asset.id}",
        "event_type" => ev.event_type,
        "from_status" => ev.from_status,
        "to_status" => ev.to_status,
        "error_message" => err,
        "timestamp" => ev.created_at.in_time_zone(TIMEZONE).iso8601,
        "time_display" => ev.created_at.in_time_zone(TIMEZONE).strftime("%I:%M %p CT")
      }
    end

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

  def determine_status(failures, quota_data, slo_summary, host_health)
    if failures.any? || slo_summary["breached"].to_i.positive? || (host_health["free_disk_gb"] && host_health["free_disk_gb"] < 15.0)
      "attention_needed"
    elsif quota_data["rate_limit_hit_at"].present? || quota_data["total_spent_units"].to_i >= quota_data["daily_budget"].to_i
      "quota_exhausted"
    else
      "nominal"
    end
  end

  def collect_deterministic_findings(published_data:, quota_data:, failure_data:, lifecycle_data:,
                                     video_timings:, ephemerality_summary:, patreon_summary:,
                                     hold_summary:, slo_summary:, host_health:, baseline_7d:,
                                     datalake_summary: {})
    went_well = []
    could_be_better = []
    findings = []

    if failure_data.empty?
      went_well << "Zero asset or Solid Queue failures recorded in this window."
    else
      could_be_better << "#{failure_data.size} failure/block event(s) recorded (#{host_health['worker_pruned_count']} worker prune(s))."
      findings << {
        "severity" => "warn",
        "code" => "window_failures",
        "category" => "reliability",
        "message" => "#{failure_data.size} failure(s) recorded in window.",
        "recommendation" => "Inspect failed jobs/assets in /jobs or bin/mp query."
      }
    end

    if quota_data["rate_limit_hit_at"].nil?
      went_well << "YouTube quota headroom preserved (#{quota_data['total_spent_units']}/#{quota_data['daily_budget']} units, #{quota_data['utilization_pct']}%)."
    else
      could_be_better << "YouTube daily quota exhausted at #{quota_data['rate_limit_time_display']}."
      findings << {
        "severity" => "warn",
        "code" => "quota_exhausted",
        "category" => "youtube",
        "message" => "Quota limit hit at #{quota_data['rate_limit_time_display']}.",
        "recommendation" => "Defer non-urgent metadata updates until 02:00 AM CT reset."
      }
    end

    if published_data.any? && quota_data["total_spent_units"].to_i.positive?
      units_per_pub = (quota_data["total_spent_units"].to_f / published_data.size).round(0).to_i
      went_well << "Published #{published_data.size} video(s) at #{units_per_pub} YouTube API units per delivery."
    end

    if host_health["newest_backup_age_hours"] && host_health["newest_backup_age_hours"] <= 36.0
      went_well << "Database backup is fresh (#{host_health['newest_backup_age_hours']}h old)."
    elsif host_health["newest_backup_age_hours"].nil? || host_health["newest_backup_age_hours"] > 36.0
      could_be_better << "Database backup is stale or missing (#{host_health['newest_backup_age_hours'] || 'none'}h old)."
      findings << {
        "severity" => "critical",
        "code" => "backup_stale",
        "category" => "host_health",
        "message" => "Latest database backup is older than 36 hours or missing.",
        "recommendation" => "Run bin/mp backup now and check Solid Queue recurring schedule."
      }
    end

    if host_health["free_disk_gb"] && host_health["free_disk_gb"] < 20.0
      could_be_better << "Free SSD disk space is low (#{host_health['free_disk_gb']} GB remaining)."
      findings << {
        "severity" => host_health["free_disk_gb"] < 15.0 ? "critical" : "warn",
        "code" => "low_disk",
        "category" => "host_health",
        "message" => "Only #{host_health['free_disk_gb']} GB free on local SSD.",
        "recommendation" => "Verify Google Drive eviction and run bin/mp service doctor."
      }
    end

    if hold_summary["total"].to_i.positive?
      editorial_count = hold_summary.dig("by_category", "EDITORIAL_REVIEW").to_i
      title_count = hold_summary.dig("by_category", "TITLE_REVIEW").to_i
      could_be_better << "#{hold_summary['total']} blocked asset(s) awaiting operator review (oldest: #{hold_summary['oldest_hold_hours']}h; #{editorial_count} editorial, #{title_count} title)."
      findings << {
        "severity" => hold_summary["oldest_hold_hours"].to_f > 72.0 ? "warn" : "info",
        "code" => "review_backlog",
        "category" => "queue",
        "message" => "#{hold_summary['total']} blocked asset(s) held for review (oldest #{hold_summary['oldest_hold_hours']}h).",
        "recommendation" => "Review editorial holds in Cockpit (/media_assets) or run bin/mp titles review."
      }
    end

    if patreon_summary["awaiting_manual_publish_count"].to_i.positive?
      findings << {
        "severity" => "info",
        "code" => "patreon_manual_queue",
        "category" => "patreon",
        "message" => "#{patreon_summary['awaiting_manual_publish_count']} staged Patreon draft(s) awaiting manual publication.",
        "recommendation" => "Review drafts in #{patreon_summary['posts_dir']}."
      }
    end

    if slo_summary["breached"].to_i.positive?
      could_be_better << "#{slo_summary['breached']} Panoramic SLO evaluation(s) breached."
    elsif slo_summary["total_evaluations"].to_i.positive?
      went_well << "All #{slo_summary['total_evaluations']} Panoramic SLO evaluation(s) healthy."
    end

    append_panoramic_audit_findings!(went_well: went_well, could_be_better: could_be_better, findings: findings)

    if video_timings.any?
      avg_ms = (video_timings.sum { |v| v["total_duration_ms"].to_f } / video_timings.size).round(0).to_i
      went_well << "Measured #{video_timings.size} operational video run(s) averaging #{(avg_ms / 1000.0).round(1)}s end-to-end."
    end

    if baseline_7d["report_count"].to_i.positive? && published_data.size > baseline_7d["avg_published"]
      went_well << "Throughput (#{published_data.size}) exceeded 7-day average (#{baseline_7d['avg_published']})."
    end

    if ephemerality_summary["evergreen_pending_sync_count"].to_i.positive?
      could_be_better << "#{ephemerality_summary['evergreen_pending_sync_count']} evergreen pin request(s) pending YouTube reconciliation."
    end

    if datalake_summary.is_a?(Hash) && datalake_summary["total_videos"].to_i.positive?
      delta_v = datalake_summary["views_delta_24h"]
      delta_str = delta_v ? " (+#{delta_v} views/24h)" : ""
      if datalake_summary["stale_sync"]
        could_be_better << "YouTube datalake sync is stale (last synced: #{datalake_summary['last_synced_at'] || 'never'})."
        findings << {
          "severity" => "warn",
          "category" => "datalake_sync",
          "message" => "YouTube datalake has not synced in over 36 hours.",
          "action" => "Run bin/mp datalake sync after quota reset or inspect YoutubeDatalakeSyncJob."
        }
      else
        went_well << "YouTube datalake fresh: #{datalake_summary['total_videos']} videos, #{datalake_summary['total_playlists']} playlists, #{datalake_summary['total_views']} total views#{delta_str}."
      end

      if datalake_summary["non_owned_stray_count"].to_i.positive?
        could_be_better << "Detected #{datalake_summary['non_owned_stray_count']} non-owned/stray video(s) inside public or archive playlists."
        findings << {
          "severity" => "warn",
          "category" => "playlist_hygiene",
          "message" => "#{datalake_summary['non_owned_stray_count']} third-party/stray video(s) found in public or archive playlists.",
          "action" => "Run bin/mp datalake taxonomy to inspect and remove stray items."
        }
      end

      if datalake_summary["metadata_drift_count"].to_i.positive?
        could_be_better << "Detected #{datalake_summary['metadata_drift_count']} video(s) with local-vs-YouTube metadata drift."
        findings << {
          "severity" => "info",
          "category" => "metadata_drift",
          "message" => "#{datalake_summary['metadata_drift_count']} linked video(s) have title, description, privacy, or playlist drift against YouTube.",
          "action" => "Run bin/mp datalake drift to review and reconcile."
        }
      end
    end

    {
      "went_well" => went_well,
      "could_be_better" => could_be_better,
      "findings" => findings
    }
  end

  def append_panoramic_audit_findings!(went_well:, could_be_better:, findings:)
    audit = PanoramicAuditService.report(since: @window_started_at)
    advisories = Array(audit[:insights]).select { |item| %w[critical warn].include?(item[:severity]) }
    if advisories.empty?
      went_well << "Panoramic View audit nominal (0 open boundary pairs or stale run anomalies)."
      return
    end

    advisories.each do |item|
      could_be_better << item[:title]
      findings << {
        "severity" => item[:severity],
        "code" => "panoramic_#{item[:code]}",
        "category" => "panoramic_#{item[:category]}",
        "message" => "#{item[:title]}: #{item[:summary]}",
        "recommendation" => item[:recommendation]
      }
    end
  rescue StandardError
    nil
  end

  def build_markdown_report(details, status)
    published = details["published_assets"]
    quota = details["quota_activity"]
    failures = details["failures"]
    lifecycle = details["overnight_lifecycle_counts"]
    queue_snap = details["queue_snapshot"]
    timings = details["video_timings"]
    ephem = details["ephemerality_summary"]
    patreon = details["patreon_summary"]
    holds = details["hold_summary"]
    health = details["host_health"]
    findings = details["deterministic_findings"]

    status_label = case status
    when "nominal" then "NOMINAL: ALL SYSTEMS HEALTHY"
    when "quota_exhausted" then "QUOTA EXHAUSTED: PUBLISHING DEFERRED TO RESET"
    else "ATTENTION NEEDED: ACTION REQUIRED"
    end

    window_str = "#{@window_started_at.strftime('%b %d, %Y, %I:%M %p CT')} to #{@window_ended_at.strftime('%b %d, %Y, %I:%M %p CT')}"

    lines = []
    lines << "# #{default_title}"
    lines << "**Observation Window**: #{window_str} (`#{@report_kind}` / `#{@trigger}`)"
    lines << "**Overall Status**: #{status_label}"
    lines << ""
    lines << "## Executive KPI Summary"
    lines << "- **Production Deliveries**: #{published.size} episodes published to YouTube"
    lines << "- **Quota Consumed**: #{quota['total_spent_units']} / #{quota['daily_budget']} units (#{quota['utilization_pct']}%)"
    lines << "- **Issues / Failures**: #{failures.size} recorded"
    lines << "- **Queue State**: #{queue_snap['staged']} staged, #{queue_snap['pending']} pending, #{queue_snap['processing']} proc, #{queue_snap['enriched']} enriched, #{queue_snap['blocked']} blocked, #{queue_snap['failed']} failed, #{queue_snap['processed']} done"
    lines << "- **Host Health**: #{health['free_disk_gb'] || '?'} GB free SSD, backup age #{health['newest_backup_age_hours'] || '?'}h"
    lines << ""

    lines << "## Production Deliveries (#{published.size})"
    if published.empty?
      lines << "_No episodes were published to production during this window._"
    else
      lines << "| Time | Series | Title | Links | Duration |"
      lines << "|---|---|---|---|---|"
      published.each do |p|
        dur_min = p["duration_seconds"].to_f > 0 ? "#{format('%.1f', p['duration_seconds'] / 60.0)}m" : "-"
        links = ["[Cockpit](#{p['cockpit_path']})"]
        links << "[YouTube](#{p['youtube_url']})" if p["youtube_url"]
        lines << "| #{p['time_display']} | #{p['target_name']} | #{p['title'].to_s.gsub('|', '\\|')} | #{links.join(' / ')} | #{dur_min} |"
      end
    end
    lines << ""

    lines << "## Per-Video Stage Timings (#{timings.size})"
    if timings.empty?
      lines << "_No operational Panoramic runs recorded in this window._"
    else
      lines << "| Asset | Series | Total | Wait | Stages | Links |"
      lines << "|---|---|---|---|---|---|"
      timings.each do |v|
        stage_str = v["stages"].map { |k, s| "#{k}: #{(s['duration_ms'].to_f / 1000.0).round(1)}s" }.join(", ")
        links = ["[Asset](#{v['cockpit_path']})", "[Trace](#{v['panoramic_path']})"]
        links << "[YouTube](#{v['youtube_url']})" if v["youtube_url"]
        lines << "| ##{v['asset_id']} #{v['title'].to_s.truncate(40).gsub('|', '\\|')} | #{v['target_slug']} | #{(v['total_duration_ms'].to_f / 1000.0).round(1)}s | #{(v['total_queue_wait_ms'].to_f / 1000.0).round(1)}s | #{stage_str} | #{links.join(' / ')} |"
      end
    end
    lines << ""

    lines << "## Ephemerality, Evergreen & Next Scheduled Expiration"
    lines << "- **Evergreen Active**: #{ephem['evergreen_active'].size} | **Pending Sync**: #{ephem['evergreen_pending_sync_count']} | **Retired in Window**: #{ephem['retired_in_window'].size}"
    if ephem["next_expirations"].any?
      nxt = ephem["next_expirations"].first
      lines << "- **Next Scheduled Expiration**: Asset ##{nxt['asset_id']} (#{nxt['title']}) in #{nxt['hours_remaining']}h (#{nxt['status_reason']})"
    end

    dl = details["datalake_summary"]
    if dl.is_a?(Hash) && dl["total_videos"].to_i.positive?
      lines << ""
      lines << "## YouTube Datalake Stats, Drift & Key Observations"
      delta_str = dl["views_delta_24h"] ? " (+#{dl['views_delta_24h']} in 24h)" : ""
      lines << "- **Channel Totals**: #{dl['total_videos']} videos (#{dl['linked_to_catalog']} linked, #{dl['unlinked_orphans']} unlinked), #{dl['total_playlists']} playlists"
      lines << "- **Audience Totals**: #{dl['total_views']} views#{delta_str} | #{dl['total_likes']} likes | #{dl['total_comments']} comments"
      lines << "- **Drift & Hygiene**: #{dl['metadata_drift_count']} metadata drift | #{dl['non_owned_stray_count']} stray non-owned items | #{dl['playlist_cleanup_actions']} taxonomy action(s) | Last sync: #{dl['last_synced_at'] || 'seeded only'}"
      if Array(dl["top_videos"]).any?
        lines << "- **Top Videos by Views**: " + Array(dl["top_videos"]).first(3).map { |v| "#{v['title']} (#{v['view_count']} views)" }.join("; ")
      end
    end
    lines << ""

    lines << "## Patreon & Manual Publication Handoff"
    lines << "- **Staged in Window**: #{patreon['staged_in_window_count']} | **Total Awaiting Manual Publish**: #{patreon['awaiting_manual_publish_count']}"
    lines << ""

    lines << "## Operator Holds & Backlog (#{holds['total']})"
    lines << "- **Oldest Hold**: #{holds['oldest_hold_hours']}h | **Breakdown**: #{holds['by_category'].map { |k, v| "#{k}: #{v}" }.join(', ')}"
    lines << ""

    lines << "## What Went Well & What Could Be Better"
    findings["went_well"].each { |item| lines << "- [+] #{item}" }
    findings["could_be_better"].each { |item| lines << "- [!] #{item}" }
    lines << ""

    attention = details["attention_ledger"] || {}
    lines << "## Errors & Video Attention Ledger"
    Array(attention["errors"]).each do |err|
      lines << "- **[ERROR]** #{err['time_display']}: #{err['subject']} - #{err['error_message']} (#{err['action_hint']})"
    end
    Array(attention["video_attention"]).each do |va|
      lines << "- **[#{va['severity'].upcase}]** Asset ##{va['asset_id']} (#{va['title']}): #{va['summary']} [Asset](#{va['cockpit_path']})"
    end
    lines << "_No errors or per-video attention flags._" if Array(attention["errors"]).empty? && Array(attention["video_attention"]).empty?
    lines << ""

    lines << "## Conveyor Throughput"
    lines << "- **Ingested**: #{lifecycle['ingested']} | **Hydrated**: #{lifecycle['hydrated']} | **Transcribed**: #{lifecycle['transcribed']} | **Enriched**: #{lifecycle['enriched']} | **Uploaded**: #{lifecycle['uploaded']} | **Captions**: #{lifecycle['captions']}"
    lines << ""

    lines.join("\n")
  end

  def collect_attention_ledger(failure_data, hold_summary, video_timings)
    run_by_asset = video_timings.each_with_object({}) { |v, h| h[v["asset_id"]] ||= v["panoramic_path"] }

    errors = failure_data.map do |f|
      subject = f["asset_id"] ? "Asset ##{f['asset_id']} (#{f['filename']})" : "Job #{f['job_class']} (##{f['job_id']})"
      hint = if f["error_message"].to_s.include?("pruned")
               "Worker restarted/pruned; check /jobs and bin/mp status"
      elsif f["asset_id"]
               "Inspect asset in Cockpit or run bin/mp retry #{f['asset_id']}"
      else
               "Inspect failed job in Mission Control (/jobs)"
      end
      {
        "time_display" => f["time_display"],
        "subject" => subject,
        "target_slug" => f["target_slug"],
        "stage" => f["to_status"] || f["queue_name"] || "failed",
        "error_message" => f["error_message"],
        "action_hint" => hint,
        "cockpit_path" => f["cockpit_path"] || "/jobs",
        "panoramic_path" => f["asset_id"] ? run_by_asset[f["asset_id"]] : nil
      }
    end

    video_attention = []
    seen_ids = {}

    # 1. Active/window assets with mindfulness flags, pinnable insights, or sync drift
    window_assets = MediaAsset.includes(:media_target)
                              .where(updated_at: @window_started_at.utc..@window_ended_at.utc)
                              .where.not(status: %w[canceled duplicate])
                              .limit(60)
    window_assets.each do |asset|
      next if asset.media_target&.test_only?

      sentiment = asset.sentiment_analysis
      if asset.mindfulness_flag?
        seen_ids[asset.id] = true
        excerpts = Array(sentiment["friction_excerpts"]).first(2)
        video_attention << {
          "asset_id" => asset.id,
          "title" => asset.title.presence || asset.filename,
          "target_slug" => asset.media_target&.slug,
          "severity" => "warn",
          "category" => "MINDFULNESS_TONE",
          "summary" => "Tone: #{asset.emotional_tone} (frustration #{(asset.frustration_score * 100).round}%): #{sentiment['mindfulness_reason'] || 'Review tone before publishing'}",
          "context_excerpts" => excerpts,
          "action_hint" => "Review tone & excerpts before publishing",
          "cockpit_path" => "/media_assets/#{asset.id}",
          "panoramic_path" => run_by_asset[asset.id],
          "youtube_url" => asset.video_id.present? ? "https://youtu.be/#{asset.video_id}" : nil
        }
      elsif asset.pinnable_candidate?
        seen_ids[asset.id] = true
        insights = Array(sentiment["insights"]).first(2)
        excerpts = insights.map { |i| i.is_a?(Hash) ? (i["quote"] || i["text"] || i.to_s) : i.to_s }
        excerpts << "Social copy: #{asset.social_copy.to_s.truncate(120)}" if asset.social_copy.present?
        video_attention << {
          "asset_id" => asset.id,
          "title" => asset.title.presence || asset.filename,
          "target_slug" => asset.media_target&.slug,
          "severity" => "info",
          "category" => "PINNABLE_INSIGHT",
          "summary" => "#{insights.size} pinnable insight(s) extracted (tempo #{sentiment['delivery_tempo_wpm'].to_i} WPM)",
          "context_excerpts" => excerpts,
          "action_hint" => "Pin top insight comment on YouTube / review social copy",
          "cockpit_path" => "/media_assets/#{asset.id}",
          "panoramic_path" => run_by_asset[asset.id],
          "youtube_url" => asset.video_id.present? ? "https://youtu.be/#{asset.video_id}" : nil
        }
      end

      quality_issue = detect_transcript_quality_issue(asset, sentiment)
      if quality_issue && !seen_ids[asset.id]
        seen_ids[asset.id] = true
        video_attention << {
          "asset_id" => asset.id,
          "title" => asset.title.presence || asset.filename,
          "target_slug" => asset.media_target&.slug,
          "severity" => quality_issue[:severity],
          "category" => "AUDIO_TRANSCRIPT_QUALITY",
          "summary" => quality_issue[:summary],
          "context_excerpts" => [],
          "action_hint" => quality_issue[:action_hint],
          "cockpit_path" => "/media_assets/#{asset.id}",
          "panoramic_path" => run_by_asset[asset.id],
          "youtube_url" => asset.video_id.present? ? "https://youtu.be/#{asset.video_id}" : nil
        }
      end
    end

    # 2. Top aged operator holds requiring action (with rich context)
    Array(hold_summary["top_aged_holds"]).first(12).each do |h|
      next if seen_ids[h["asset_id"]]

      excerpts = []
      excerpts << "Transcript: #{h['transcript_excerpt']}" if h["transcript_excerpt"].present?
      meta_bits = []
      meta_bits << "#{h['duration_seconds']}s" if h["duration_seconds"]
      meta_bits << "#{h['word_count']}w" if h["word_count"]
      meta_bits << (h["has_gps"] ? "GPS: present" : "GPS: none")
      meta_bits << "Upload session active" if h["has_upload_session"]

      video_attention << {
        "asset_id" => h["asset_id"],
        "title" => h["title"] || h["filename"],
        "target_slug" => h["target_slug"],
        "severity" => h["age_hours"].to_f > 72.0 ? "warn" : "info",
        "category" => h["category"],
        "summary" => "Held #{h['age_hours']}h (#{meta_bits.join(' | ')}): #{h['reason']}",
        "context_excerpts" => excerpts,
        "action_hint" => h["recommended_action"] || "Inspect hold in Cockpit",
        "cockpit_path" => h["cockpit_path"],
        "panoramic_path" => run_by_asset[h["asset_id"]],
        "youtube_url" => nil
      }
    end

    {
      "errors_count" => errors.size,
      "errors" => errors,
      "video_attention_count" => video_attention.size,
      "video_attention" => video_attention
    }
  end

  def detect_transcript_quality_issue(asset, sentiment)
    wpm = sentiment["delivery_tempo_wpm"].to_f
    word_count = asset.transcript_text.to_s.split.size

    if asset.processed? && asset.transcript_vtt.blank?
      { severity: "warn", summary: "Processed video is missing WebVTT captions.", action_hint: "Re-run caption sync or transcription" }
    elsif asset.transcript_text.present? && word_count < 40
      { severity: "info", summary: "Short transcript (#{word_count} words); below 40-word topic threshold.", action_hint: "Review title manually or merge clip" }
    elsif wpm.positive? && (wpm < 80.0 || wpm > 210.0)
      { severity: "info", summary: "Unusual speaking tempo (#{wpm.round(0)} WPM).", action_hint: "Check audio/transcription pacing in Cockpit" }
    end
  end

  def collect_error_clusters
    since_30d = @window_ended_at.utc - 30.days
    clusters = Hash.new { |h, k| h[k] = { "signature" => k, "window_count" => 0, "count_30d" => 0, "last_seen_at" => nil, "sample_message" => nil } }

    record_cluster = lambda do |raw_msg, ts|
      sig = normalize_error_signature(raw_msg)
      entry = clusters[sig]
      entry["count_30d"] += 1
      entry["window_count"] += 1 if ts >= @window_started_at.utc && ts <= @window_ended_at.utc
      if entry["last_seen_at"].nil? || ts > Time.parse(entry["last_seen_at"])
        entry["last_seen_at"] = ts.in_time_zone(TIMEZONE).iso8601
        entry["sample_message"] = raw_msg.to_s.gsub(/\s+/, " ").strip.truncate(120)
      end
    end

    MediaAssetEvent.includes(:media_asset)
                   .where(event_type: %w[failed blocked], created_at: since_30d..@window_ended_at.utc)
                   .find_each do |ev|
      msg = ev.media_asset&.error_message.presence || ev.details&.dig("error").presence || "Workflow halted"
      record_cluster.call(msg, ev.created_at)
    end

    if defined?(SolidQueue::FailedExecution)
      SolidQueue::FailedExecution.where(created_at: since_30d..@window_ended_at.utc).find_each do |fe|
        msg = fe.error&.dig("message") || "Solid Queue execution error"
        record_cluster.call(msg, fe.created_at)
      end
    end

    clusters.values.sort_by { |c| [-c["window_count"], -c["count_30d"]] }.first(10)
  end

  def collect_youtube_stats_snapshot
    return [] unless @fetch_youtube_stats

    assets = MediaAsset.includes(:media_target)
                       .where(status: :processed, privacy: "public")
                       .where.not(video_id: [nil, ""])
                       .joins(:media_target)
                       .where(media_targets: { test_only: false })
                       .order(Arel.sql("COALESCE(media_assets.published_at, media_assets.created_at) DESC"))
                       .limit(50)
                       .to_a
    return [] if assets.empty?

    prev_report = DailyActivityReport.where("window_ended_at < ?", @window_ended_at).order(window_ended_at: :desc).first
    prev_by_vid = (prev_report&.youtube_stats_snapshot || []).index_by { |s| s["video_id"] }

    items = YoutubeClient.new.get_videos(assets.map(&:video_id))
    by_vid = items.index_by { |it| it["id"] }

    assets.filter_map do |asset|
      remote = by_vid[asset.video_id]
      next unless remote

      stats = remote["statistics"] || {}
      views = stats["viewCount"].to_i
      likes = stats["likeCount"].to_i
      comments = stats["commentCount"].to_i
      prev = prev_by_vid[asset.video_id]

      {
        "asset_id" => asset.id,
        "title" => asset.title.presence || asset.filename,
        "target_slug" => asset.media_target&.slug,
        "video_id" => asset.video_id,
        "youtube_url" => "https://youtu.be/#{asset.video_id}",
        "cockpit_path" => "/media_assets/#{asset.id}",
        "views" => views,
        "likes" => likes,
        "comments" => comments,
        "delta_views" => prev ? (views - prev["views"].to_i) : nil,
        "delta_likes" => prev ? (likes - prev["likes"].to_i) : nil,
        "delta_comments" => prev ? (comments - prev["comments"].to_i) : nil
      }
    end
  rescue StandardError => e
    Rails.logger.warn("[DailyActivityReportService] YouTube stats snapshot skipped: #{e.message}") if defined?(Rails)
    []
  end

  def collect_datalake_summary
    present = YoutubeVideo.present_on_youtube
    canonical_channel_id = YoutubeVideo.where.not(media_asset_id: nil).group(:channel_id).count.max_by { |_, c| c }&.first
    owned = canonical_channel_id.present? ? present.where(channel_id: canonical_channel_id) : present.where.not(media_asset_id: nil)
    owned_ids = owned.pluck(:id)
    last_synced = YoutubeVideo.maximum(:synced_at)
    drift = PipelineInquiryService.drift(limit: 25)
    taxonomy = PipelineInquiryService.taxonomy
    non_owned_strays = Array(taxonomy[:cleanup_plan]).select { |a| a[:action] == "remove_non_owned_videos" }.sum { |a| a[:video_count].to_i }

    snapshot_dates = YoutubeVideoSnapshot.distinct.order(captured_on: :desc).limit(2).pluck(:captured_on)
    views_delta_24h = nil
    likes_delta_24h = nil
    comments_delta_24h = nil
    if snapshot_dates.size == 2 && owned_ids.any?
      latest_totals = YoutubeVideoSnapshot.where(youtube_video_id: owned_ids, captured_on: snapshot_dates[0]).pick(
        Arel.sql("COALESCE(SUM(view_count), 0)"),
        Arel.sql("COALESCE(SUM(like_count), 0)"),
        Arel.sql("COALESCE(SUM(comment_count), 0)")
      )
      prior_totals = YoutubeVideoSnapshot.where(youtube_video_id: owned_ids, captured_on: snapshot_dates[1]).pick(
        Arel.sql("COALESCE(SUM(view_count), 0)"),
        Arel.sql("COALESCE(SUM(like_count), 0)"),
        Arel.sql("COALESCE(SUM(comment_count), 0)")
      )
      views_delta_24h = latest_totals[0].to_i - prior_totals[0].to_i
      likes_delta_24h = latest_totals[1].to_i - prior_totals[1].to_i
      comments_delta_24h = latest_totals[2].to_i - prior_totals[2].to_i
    end

    top_videos = owned.by_views.limit(5).map do |v|
      {
        "video_id" => v.video_id,
        "title" => v.title,
        "view_count" => v.view_count,
        "like_count" => v.like_count,
        "comment_count" => v.comment_count
      }
    end

    {
      "api_units_used" => 0,
      "total_videos" => owned.count,
      "all_cached_videos" => YoutubeVideo.count,
      "linked_to_catalog" => owned.where.not(media_asset_id: nil).count,
      "unlinked_orphans" => owned.unlinked.count,
      "missing_on_youtube" => YoutubeVideo.missing_on_youtube.count,
      "total_playlists" => YoutubePlaylist.count,
      "total_snapshots" => YoutubeVideoSnapshot.count,
      "total_views" => owned.sum(:view_count),
      "total_likes" => owned.sum(:like_count),
      "total_comments" => owned.sum(:comment_count),
      "views_delta_24h" => views_delta_24h,
      "likes_delta_24h" => likes_delta_24h,
      "comments_delta_24h" => comments_delta_24h,
      "metadata_drift_count" => drift[:drift_count],
      "non_owned_stray_count" => non_owned_strays,
      "playlist_cleanup_actions" => taxonomy.dig(:summary, :cleanup_action_count).to_i,
      "last_synced_at" => last_synced&.iso8601,
      "stale_sync" => last_synced.nil? || last_synced < 36.hours.ago,
      "top_videos" => top_videos
    }
  rescue StandardError => e
    Rails.logger.warn("[DailyActivityReportService] Datalake summary skipped: #{e.message}") if defined?(Rails)
    {}
  end

  def collect_downstream_sync_summary
    window = @window_started_at.utc..@window_ended_at.utc
    canonical_enqueued = MediaAssetEvent.where(event_type: "canonical_transcription_enqueued", created_at: window).count
    site_synced = MediaAssetEvent.where(event_type: "site_synced", created_at: window).count

    drifted = MediaAsset.includes(:media_target)
                        .joins(:media_target)
                        .where(status: :processed, media_targets: { test_only: false })
                        .where.not(sync_state: "synced")
                        .order(updated_at: :desc)
                        .limit(10)
                        .map do |a|
      {
        "asset_id" => a.id,
        "title" => a.title.presence || a.filename,
        "target_slug" => a.media_target&.slug,
        "sync_state" => a.sync_state,
        "cockpit_path" => "/media_assets/#{a.id}"
      }
    end

    {
      "canonical_enqueued_count" => canonical_enqueued,
      "site_synced_count" => site_synced,
      "drifted_count" => MediaAsset.joins(:media_target).where(status: :processed, media_targets: { test_only: false }).where.not(sync_state: "synced").count,
      "drifted_assets" => drifted
    }
  end

  def collect_ahoy_summary
    return { "visits" => 0, "events" => 0, "top_events" => {} } unless defined?(Ahoy::Visit) && defined?(Ahoy::Event)

    window = @window_started_at.utc..@window_ended_at.utc
    {
      "visits" => Ahoy::Visit.where(started_at: window).count,
      "events" => Ahoy::Event.where(time: window).count,
      "top_events" => Ahoy::Event.where(time: window).group(:name).order("count_all DESC").limit(5).count
    }
  rescue StandardError
    { "visits" => 0, "events" => 0, "top_events" => {} }
  end

  def normalize_error_signature(msg)
    msg.to_s
       .gsub(/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/i, "<UUID>")
       .gsub(/\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}:\d{2}(?:\.\d+)?(?:\s?[A-Z]{2,4}|Z)?/, "<TIMESTAMP>")
       .gsub(/#\d+/, "#<ID>")
       .gsub(/\b\d+\b/, "<N>")
       .gsub(/\s+/, " ")
       .strip
       .truncate(90)
  end

  def persist_to_disk!(report, markdown, details)
    dir = self.class.reports_dir
    FileUtils.mkdir_p(dir)

    suffix = report.daily? ? report.report_date.to_s : "ondemand-#{report.id}"
    File.write(File.join(dir, "report-#{suffix}.md"), markdown)
    File.write(File.join(dir, "report-#{suffix}.json"), JSON.pretty_generate(details))
  rescue StandardError => e
    Rails.logger.warn("[DailyActivityReportService] Failed to persist report to disk: #{e.message}") if defined?(Rails)
  end
end
