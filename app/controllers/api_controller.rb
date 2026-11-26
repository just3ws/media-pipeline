# frozen_string_literal: true

class ApiController < ApplicationController
  def status
    render json: PipelineStatusService.payload
  end

  def capabilities
    render json: PipelineInquiryService.capabilities
  end

  def datalake
    limit = params[:limit].present? ? params[:limit].to_i : 20
    render json: PipelineInquiryService.datalake(limit: limit)
  end

  def drift
    limit = params[:limit].present? ? params[:limit].to_i : 50
    render json: PipelineInquiryService.drift(target: params[:target].presence, limit: limit)
  end

  def plan
    include_captions = params[:include_captions].nil? ? true : ActiveModel::Type::Boolean.new.cast(params[:include_captions])
    render json: PipelineInquiryService.plan(include_captions: include_captions, target: params[:target].presence)
  end

  def taxonomy
    render json: PipelineInquiryService.taxonomy
  end

  def youtube_requests
    limit = params[:limit].present? ? [params[:limit].to_i, 100].min : 25
    limit = 25 if limit <= 0
    days = params[:days].present? ? [params[:days].to_i, 90].min : 7
    days = 7 if days <= 0
    operation = params[:operation].presence
    error_only = ActiveModel::Type::Boolean.new.cast(params[:errors] || params[:error_only])

    summary = YoutubeRequestLoggerService.summary(days: days)
    entries = YoutubeRequestLoggerService.read_entries(
      limit: limit,
      days: days,
      operation: operation,
      error_only: error_only
    )

    render json: {
      summary: summary,
      requests: entries
    }
  end

  def reports
    limit = params[:limit].present? ? [params[:limit].to_i, 90].min : 14
    limit = 14 if limit <= 0
    reports = DailyActivityReport.recent_first.limit(limit)
    render json: {
      reports: reports.as_json
    }
  end

  def report_detail
    target_date = if params[:date].present?
                    Date.parse(params[:date].to_s) rescue Date.current
    else
                    Date.current
    end
    report = DailyActivityReport.daily.find_by(report_date: target_date) || DailyActivityReportService.generate_report(target_date)
    render json: report.as_json
  end

  def report_compare
    ids = Array(params[:ids]).flat_map { |v| v.to_s.split(",") }.map(&:strip).reject(&:blank?)
    if ids.size < 2
      render json: { error: "Provide at least 2 report ids or dates via ?ids=..." }, status: :unprocessable_entity
      return
    end

    render json: ReportComparisonService.compare(ids)
  rescue ArgumentError => e
    render json: { error: e.message }, status: :unprocessable_entity
  end
end
