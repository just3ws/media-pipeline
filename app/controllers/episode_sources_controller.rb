# frozen_string_literal: true

class EpisodeSourcesController < ApplicationController
  PAGE_SIZE = 30

  def index
    catalog = EpisodeSourceCatalogStore.read
    unless catalog
      @catalog_unavailable = true
      @sources = []
      return
    end

    @snapshot_id = catalog.fetch("snapshot_id")
    @counts = catalog.fetch("sources").group_by { |source| source.fetch("eligibility") }.transform_values(&:length)
    @status = %w[candidate held approved removed all].include?(params[:status]) ? params[:status] : "candidate"
    @kind = params[:kind].to_s
    @page = [params[:page].to_i, 1].max
    filtered = catalog.fetch("sources")
    filtered = filtered.select { |source| source["eligibility"] == @status } unless @status == "all"
    filtered = filtered.select { |source| source["kind"] == @kind } if EpisodeSourceDrawService::SOURCE_KINDS.include?(@kind)
    if params[:search].present?
      needle = params[:search].strip.downcase
      filtered = filtered.select do |source|
        source["source_id"].downcase.include?(needle) || source["canonical_url"].downcase.include?(needle)
      end
    end
    @total_count = filtered.length
    @sources = filtered.slice((@page - 1) * PAGE_SIZE, PAGE_SIZE) || []
    @has_previous = @page > 1
    @has_next = @page * PAGE_SIZE < @total_count
  rescue StandardError
    @catalog_unavailable = true
    @sources = []
  end

  def show
    catalog = EpisodeSourceCatalogStore.read
    @snapshot_id = catalog&.fetch("snapshot_id")
    @source = catalog&.fetch("sources")&.find do |entry|
      entry["source_id"] == params[:id] && entry["eligibility"] == "approved" && entry["visibility"] == "public"
    end
    return head :not_found unless @source

    @record = EpisodeSourceContentStore.new.read(@source.fetch("source_id"))
    @content_stale = @record && (
      @record["canonical_url"] != @source["canonical_url"] ||
      @record["content_revision"] != @source["content_revision"]
    )
    @record = nil if @content_stale
  rescue StandardError
    head :not_found
  end

  def retrieve
    result = EpisodeSourceContentService.new.retrieve(
      source_id: params[:id], catalog: EpisodeSourceCatalogStore.read
    )
    if result.stored?
      redirect_to episode_source_path(params[:id]), notice: "Content was pattern-screened and stored for human review. No-pattern results are not privacy clearance."
    else
      details = (result.finding_codes + [result.error_code]).compact.uniq.join(", ")
      redirect_to episode_sources_path(status: "approved"), alert: "Content was withheld from review storage (#{details.presence || "source_retrieval_failed"})."
    end
  rescue StandardError
    redirect_to episode_sources_path(status: "approved"), alert: "Content was withheld from review storage (source_retrieval_failed)."
  end

  def add_code_file
    input = params.require(:code_file).permit(:expected_snapshot_id, :path, :start_line, :end_line)
    result = EpisodeGithubFileSourceService.new.add(
      repository_source_id: params[:id], path: input[:path],
      start_line: Integer(input[:start_line], 10), end_line: Integer(input[:end_line], 10),
      expected_snapshot_id: input[:expected_snapshot_id]
    )
    if result.available?
      notice = result.created? ? "Revision-pinned file candidate added. Review its rights before retrieving code." : "This revision-pinned file candidate is already in the catalog."
      redirect_to episode_sources_path(status: "candidate", kind: "github_file"), notice: notice
    else
      redirect_to episode_source_path(params[:id]), alert: "File candidate was not added (#{result.error_code || "invalid_code_locator"})."
    end
  rescue ActionController::ParameterMissing, ArgumentError
    redirect_to episode_source_path(params[:id]), alert: "File candidate was not added (invalid_code_locator)."
  end

  def content_review
    input = params.require(:content_review).permit(:content_sha256, :decision, :hold_code)
    result = EpisodeSourceContentService.new.review(
      source_id: params[:id],
      expected_content_sha256: input[:content_sha256],
      decision: input[:decision],
      hold_code: input[:decision] == "hold" ? input[:hold_code].presence : nil
    )
    if result.status == "review_recorded"
      redirect_to episode_source_path(params[:id]), notice: "Content review recorded as local_operator for this exact content hash."
    else
      redirect_to episode_source_path(params[:id]), alert: "Content review was not saved (#{result.error_code || "review_failed"})."
    end
  rescue ActionController::ParameterMissing
    redirect_to episode_source_path(params[:id]), alert: "Content review was not saved (invalid_review)."
  end

  def review
    review_input = params.require(:review).permit(:expected_snapshot_id, :decision, :visibility, :rights, :consent, :hold_code)
    result = EpisodeSourceReviewService.review(
      source_id: params[:id],
      expected_snapshot_id: review_input[:expected_snapshot_id],
      decision: review_input[:decision],
      visibility: review_input[:visibility],
      rights: review_input[:rights],
      consent: review_input[:consent],
      hold_code: review_input[:hold_code].presence
    )

    if result.saved?
      redirect_to episode_sources_path(status: "candidate"), notice: "Source decision recorded as local_operator. Review the updated corpus snapshot before drawing again."
    else
      redirect_to episode_sources_path(status: params[:status].presence || "candidate"), alert: "Source review was not saved (#{result.error_code || "review_failed"}). Refresh the catalog and try again."
    end
  rescue ActionController::ParameterMissing
    redirect_to episode_sources_path, alert: "Source review was not saved (invalid_review)."
  end

  private

  def current_catalog_source
    catalog = EpisodeSourceCatalogStore.read
    source = catalog.fetch("sources").find { |entry| entry["source_id"] == params[:id] }
    return unless source && source["eligibility"] == "approved" && source["visibility"] == "public"

    source
  end
end
