# frozen_string_literal: true

require "securerandom"
require_relative "../services/episode_package_revision_service"
require_relative "../services/episode_package_approval_service"

class EpisodeWorkbenchController < ApplicationController
  def index
    @attempt = default_attempt
    load_page_data
  end

  def create
    input = params.require(:workbench).permit(:question, :seed, :topics, :limit, :include_source_ids, :exclude_source_ids, kinds: [])
    @attempt = {
      question: input[:question].to_s,
      seed: input[:seed].presence || SecureRandom.hex(12),
      topics: input[:topics].to_s,
      limit: input[:limit].presence || "1",
      kinds: Array(input[:kinds]).reject(&:blank?),
      include_source_ids: input[:include_source_ids].to_s,
      exclude_source_ids: input[:exclude_source_ids].to_s
    }
    filters = {
      "kinds" => @attempt.fetch(:kinds),
      "topics" => @attempt.fetch(:topics).split(",").map(&:strip).reject(&:empty?),
      "include_source_ids" => @attempt.fetch(:include_source_ids).split(/[\s,]+/).reject(&:empty?),
      "exclude_source_ids" => @attempt.fetch(:exclude_source_ids).split(/[\s,]+/).reject(&:empty?)
    }
    @result = EpisodeWorkbenchService.new.run(
      question: @attempt.fetch(:question), seed: @attempt.fetch(:seed), filters: filters,
      limit: Integer(@attempt.fetch(:limit), 10)
    )
    return redirect_to episode_workbench_run_path(@result.run_id) if @result.candidate_ready?

    load_page_data
    render :index, status: :unprocessable_entity
  rescue ActionController::ParameterMissing, ArgumentError
    @attempt ||= default_attempt
    @result = EpisodeWorkbenchService::Result.new(
      status: "held", draw: nil, run_id: nil, error_code: "invalid_workbench_input", finding_codes: []
    )
    load_page_data
    render :index, status: :unprocessable_entity
  end

  def show_run
    @run = EpisodeResearchRunStore.new.read(params[:id])
    return head :not_found unless @run

    @source_records = catalog_sources(@run.fetch("selected_source_ids"))
    @result_sha256 = @run.fetch("result_sha256")
  rescue StandardError
    head :not_found
  end

  def review
    input = params.require(:review).permit(:result_sha256, :decision)
    saved = EpisodeWorkbenchService.new.review(
      run_id: params[:id], expected_result_sha256: input[:result_sha256], decision: input[:decision]
    )
    notice = input[:decision] == "develop" ?
      "Candidate selected for separate fact-checking. This is not episode or publication approval." :
      "Candidate held; its question and draft were removed from local storage."
    if saved
      redirect_to episode_workbench_run_path(params[:id]), notice: notice
    else
      redirect_to episode_workbench_run_path(params[:id]), alert: "Candidate review was not saved (stale_or_invalid_review)."
    end
  rescue ActionController::ParameterMissing
    redirect_to episode_workbench_run_path(params[:id]), alert: "Candidate review was not saved (invalid_review)."
  end

  def create_package
    result = EpisodePackageDraftService.new.build(run_id: params[:id])
    if result.created?
      redirect_to episode_workbench_package_path(result.package_id),
        notice: "Private article and episode-script candidate created; privacy, rights, factuality, and editorial reviews remain pending."
    else
      redirect_to episode_workbench_run_path(params[:id]), alert: "Package draft held (#{result.error_code})."
    end
  end

  def show_package
    @record = EpisodePackageDraftStore.new.read(params[:id])
    return head :not_found unless @record

    @package = @record["package"]
  rescue StandardError
    head :not_found
  end

  def review_package
    input = params.require(:review).permit(:package_sha256, :decision, :review_type, :claim_id, :confirmed)
    if input[:decision] == "approve_for_render"
      approval = EpisodePackageApprovalService.new.approve(
        package_id: params[:id], expected_package_sha256: input[:package_sha256]
      )
      if approval.approved?
        redirect_to episode_workbench_package_path(params[:id]),
          notice: "Package approved for local rendering. It has not been staged or published."
      else
        redirect_to episode_workbench_package_path(params[:id]),
          alert: "Package is not approved for rendering (#{approval.error_codes.join(', ')})."
      end
      return
    end

    store = EpisodePackageDraftStore.new
    saved = if %w[develop hold].include?(input[:decision])
      store.review(
        package_id: params[:id],
        expected_package_sha256: input[:package_sha256],
        decision: input[:decision]
      )
    else
      store.record_review(
        package_id: params[:id], expected_package_sha256: input[:package_sha256],
        review_type: input[:review_type], decision: input[:decision], claim_id: input[:claim_id],
        confirmed: input[:confirmed] == "1"
      )
    end
    if saved
      updated = store.read(params[:id])
      notice = if updated&.fetch("status") == "held"
        "Package held; article and script were removed from private storage."
      elsif input[:decision] == "develop"
        "Package selected for separate human fact-checking; this is not publication approval."
      else
        "Human review saved. The package hash changed; reload before recording another review."
      end
      redirect_to episode_workbench_package_path(params[:id]), notice: notice
    else
      redirect_to episode_workbench_package_path(params[:id]), alert: "Package review was not saved (stale_or_invalid_review)."
    end
  rescue ActionController::ParameterMissing
    redirect_to episode_workbench_package_path(params[:id]), alert: "Package review was not saved (invalid_review)."
  end

  def revise_package
    input = params.require(:revision).permit(:package_sha256, :article_content, :script_content)
    result = EpisodePackageRevisionService.new.revise(
      package_id: params[:id], expected_package_sha256: input[:package_sha256],
      article_content: input[:article_content], script_content: input[:script_content]
    )
    if result.revised?
      redirect_to episode_workbench_package_path(params[:id]),
        notice: "Revision saved and rescanned. Claim, privacy, rights, and editorial reviews were reset."
    else
      redirect_to episode_workbench_package_path(params[:id]),
        alert: "Revision was not saved (#{result.error_code}; #{result.finding_codes.join(', ')}). Submitted text was not stored."
    end
  rescue ActionController::ParameterMissing
    redirect_to episode_workbench_package_path(params[:id]), alert: "Revision was not saved (invalid_revision)."
  end

  private

  def load_page_data
    @catalog = EpisodeSourceCatalogStore.read
    sources = Array(@catalog && @catalog["sources"])
    @counts = sources.group_by { |source| source["eligibility"] }.transform_values(&:length)
    @recent_runs = EpisodeResearchRunStore.new.recent(limit: 10)
    @recent_packages = EpisodePackageDraftStore.new.recent(limit: 10)
  rescue StandardError
    @catalog = nil
    @counts = {}
    @recent_runs = []
    @recent_packages = []
  end

  def default_attempt
    { question: "", seed: SecureRandom.hex(12), topics: "", limit: "1", kinds: EpisodeSourceContentService::ALLOWED_KINDS,
      include_source_ids: "", exclude_source_ids: "" }
  end

  def catalog_sources(source_ids)
    catalog = EpisodeSourceCatalogStore.read
    entries = Array(catalog && catalog["sources"]).index_by { |source| source["source_id"] }
    source_ids.filter_map { |source_id| entries[source_id] }
  end
end
