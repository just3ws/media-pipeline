# frozen_string_literal: true

class ApiController < ApplicationController
  def status
    render json: PipelineStatusService.payload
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
end
