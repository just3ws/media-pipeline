# frozen_string_literal: true

class ErrorsController < ApplicationController
  def index
    @show_resolved = params[:status] == "resolved"
    scope = PipelineError.includes(:media_asset).recent_first
    @errors = (@show_resolved ? scope.where.not(resolved_at: nil) : scope.unresolved).limit(100)
    @unresolved_count = PipelineError.unresolved.count
    @resolved_count = PipelineError.where.not(resolved_at: nil).count
  end

  def resolve
    error = PipelineError.find(params[:id])
    error.resolve!
    redirect_to errors_path, notice: "Marked #{error.exception_class} (#{error.occurrences_count}x) as resolved."
  end

  def reopen
    error = PipelineError.find(params[:id])
    error.reopen!
    redirect_to errors_path(status: "resolved"), notice: "Reopened #{error.exception_class}."
  end
end
