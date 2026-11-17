# frozen_string_literal: true

require "csv"

class ReportsController < ApplicationController
  def index
    scope = DailyActivityReport.recent_first
    scope = scope.where(report_kind: params[:kind]) if DailyActivityReport::REPORT_KINDS.include?(params[:kind])
    scope = scope.where(status: params[:status]) if DailyActivityReport::STATUSES.include?(params[:status])
    scope = scope.where(trigger: params[:trigger]) if DailyActivityReport::TRIGGERS.include?(params[:trigger])
    if params[:q].present?
      term = "%#{ActiveRecord::Base.sanitize_sql_like(params[:q].strip)}%"
      scope = scope.where("title ILIKE ? OR CAST(report_date AS TEXT) ILIKE ?", term, term)
    end

    @reports = scope.limit(100)
    @series_options = MediaTarget.where(test_only: false).order(:series_name).pluck(:series_name, :slug)
    @catalog_counts = {
      total: DailyActivityReport.count,
      daily: DailyActivityReport.daily.count,
      on_demand: DailyActivityReport.on_demand.count,
      attention_needed: DailyActivityReport.where(status: "attention_needed").count
    }
  end

  def show
    @report = if params[:id].to_s.match?(/\A\d+\z/)
                DailyActivityReport.find(params[:id])
    else
                DailyActivityReport.daily.find_by!(report_date: Date.parse(params[:id].to_s))
    end
    @prev_report = DailyActivityReport.where("window_ended_at < ?", @report.window_ended_at).order(window_ended_at: :desc).first
    @next_report = DailyActivityReport.where("window_ended_at > ?", @report.window_ended_at).order(window_ended_at: :asc).first
    @sidebar_reports = DailyActivityReport.recent_first.limit(25)

    respond_to do |format|
      format.html
      format.json { render json: @report.as_json }
      format.text do
        send_data @report.summary_markdown,
                  filename: "report-#{@report.report_date}-#{@report.id}.md",
                  type: "text/markdown; charset=utf-8"
      end
      format.csv do
        send_data build_csv(@report),
                  filename: "report-#{@report.report_date}-#{@report.id}.csv",
                  type: "text/csv; charset=utf-8"
      end
    end
  end

  def exceptions
    @report = if params[:report_id].present?
                DailyActivityReport.find(params[:report_id])
    else
                DailyActivityReport.recent_first.first || DailyActivityReportService.generate_report(Date.current)
    end
    @attention = @report.attention_ledger
    @clusters = @report.error_clusters
    @available_reports = DailyActivityReport.recent_first.limit(20)
  end

  def compare
    @available_reports = DailyActivityReport.recent_first.limit(45)
    ids = Array(params[:ids]).flat_map { |v| v.to_s.split(",") }.map(&:strip).reject(&:blank?)

    if ids.size >= 2
      @comparison = ReportComparisonService.compare(ids)
      @selected_ids = @comparison["reports"].map { |r| r["id"] }
    elsif @available_reports.size >= 2 && params[:ids].blank?
      default_pair = @available_reports.first(2)
      @comparison = ReportComparisonService.compare(default_pair)
      @selected_ids = @comparison["reports"].map { |r| r["id"] }
    else
      @selected_ids = ids.map(&:to_i)
      @comparison_error = "Select at least 2 historical reports to compare."
    end
  rescue ArgumentError => e
    @comparison_error = e.message
    @selected_ids = []
  end

  def generate
    zone = ActiveSupport::TimeZone[DailyActivityReportService::TIMEZONE]
    now = Time.current.in_time_zone(zone)
    series_slug = params[:series_slug].presence

    report = case params[:preset].to_s
    when "since_last"
               DailyActivityReportService.generate_since_last(ended_at: now)
    when "last_24h"
               DailyActivityReportService.generate_range(
                 started_at: now - 24.hours,
                 ended_at: now,
                 series_slug: series_slug,
                 title: "Last 24 Hours (#{now.strftime('%b %d %H:%M CT')})#{series_slug ? " [#{series_slug}]" : ''}"
               )
    when "last_7d"
               DailyActivityReportService.generate_range(
                 started_at: now - 7.days,
                 ended_at: now,
                 series_slug: series_slug,
                 title: "Last 7 Days (#{(now - 7.days).strftime('%b %d')} - #{now.strftime('%b %d CT')})#{series_slug ? " [#{series_slug}]" : ''}"
               )
    when "custom"
               started_at = zone.parse(params[:started_at].to_s)
               ended_at = zone.parse(params[:ended_at].to_s)
               if started_at.nil? || ended_at.nil? || started_at >= ended_at
                 redirect_to reports_path, alert: "Provide a valid start and end time (start must be before end)."
                 return
               end
               DailyActivityReportService.generate_range(started_at: started_at, ended_at: ended_at, series_slug: series_slug)
    else
               target_date = params[:date].present? ? Date.parse(params[:date].to_s) : Date.current
               DailyActivityReportService.generate_report(target_date, force: true, trigger: "on_demand")
    end

    redirect_to report_path(report), notice: "Generated #{report.display_title}."
  end

  def mark_patreon_published
    PatreonCompanionPostService.mark_published!(params[:file_name], patreon_url: params[:patreon_url])
    redirect_back fallback_location: reports_path, notice: "Marked Patreon draft #{File.basename(params[:file_name].to_s)} as published."
  rescue ArgumentError => e
    redirect_back fallback_location: reports_path, alert: e.message
  end

  def destroy
    report = DailyActivityReport.find(params[:id])
    if report.daily?
      redirect_to reports_path, alert: "Canonical daily reports are immutable and cannot be deleted."
    else
      report.destroy!
      redirect_to reports_path, notice: "Removed on-demand snapshot #{report.display_title}."
    end
  end

  private

  def build_csv(report)
    CSV.generate(headers: true) do |csv|
      csv << %w[report_id report_date report_kind trigger status asset_id title target_slug video_id youtube_url total_duration_ms total_queue_wait_ms]
      timings = report.video_timings
      if timings.any?
        timings.each do |v|
          csv << [
            report.id, report.report_date, report.report_kind, report.trigger, report.status,
            v["asset_id"], v["title"], v["target_slug"], v["video_id"], v["youtube_url"],
            v["total_duration_ms"], v["total_queue_wait_ms"]
          ]
        end
      else
        csv << [report.id, report.report_date, report.report_kind, report.trigger, report.status, nil, report.display_title, nil, nil, nil, nil, nil]
      end
    end
  end
end
