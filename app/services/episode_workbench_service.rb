# frozen_string_literal: true

require "digest"
require "json"
require "securerandom"
require "time"
require_relative "episode_source_catalog_store"
require_relative "episode_source_content_service"
require_relative "episode_source_draw_service"
require_relative "episode_research_provider"
require_relative "episode_research_run_store"
require_relative "pipeline_config_service"

class EpisodeWorkbenchService
  MAX_QUESTION_BYTES = EpisodeResearchProvider::MAX_QUESTION_BYTES

  Result = Data.define(:status, :draw, :run_id, :error_code, :finding_codes) do
    def candidate_ready? = status == "draft_requires_human_review"
  end

  def initialize(catalog_store: EpisodeSourceCatalogStore, content_service: EpisodeSourceContentService.new,
    draw_service: EpisodeSourceDrawService, provider: EpisodeResearchProvider, run_store: EpisodeResearchRunStore.new,
    clock: -> { Time.now.utc })
    @catalog_store = catalog_store
    @content_service = content_service
    @draw_service = draw_service
    @provider = provider
    @run_store = run_store
    @clock = clock
  end

  def run(question:, seed:, filters: {}, limit: 1, automation_policy_id: nil,
    scanner_path: PipelineConfigService.public_surface_scanner_path)
    return held(nil, "invalid_question") unless valid_question?(question)
    return held(nil, "source_kind_not_retrievable") unless requested_kinds_supported?(filters)

    catalog = @catalog_store.read
    return held(nil, "source_catalog_unavailable") unless catalog

    selected_filters = filters.merge("kinds" => normalized_kinds(filters))
    draw = @draw_service.draw(catalog: catalog, seed: seed, filters: selected_filters, limit: limit)
    return held(draw, draw.error_code || draw.status) unless draw.status == "draw_ready"

    if automation_policy_id && automation_policy_id != EpisodeAutomatedSourceReviewService::POLICY_ID
      return held(draw, "automation_policy_not_allowed")
    end

    model_sources = draw.selected_sources.map do |source|
      if automation_policy_id
        @content_service.autonomous_model_input_record(
          source_id: source.fetch("source_id"), catalog: catalog, scanner_path: scanner_path
        )
      else
        @content_service.model_input_record(source_id: source.fetch("source_id"), catalog: catalog)
      end
    end
    if automation_policy_id
      model_sources = model_sources.compact
      if model_sources.length < limit
        max_alternate_attempts = [limit * 4, draw.alternates.length].min
        draw.alternates.first(max_alternate_attempts).each do |alt|
          break if model_sources.length >= limit

          candidate = @content_service.autonomous_model_input_record(
            source_id: alt.fetch("source_id"), catalog: catalog, scanner_path: scanner_path
          )
          model_sources << candidate if candidate
        end
      end
      if model_sources.empty?
        return held(draw, "source_content_review_required", draw.selected_sources.map { |source| source.fetch("source_id") })
      end
    elsif model_sources.any?(&:nil?)
      return held(draw, "source_content_review_required", draw.selected_sources.map { |source| source.fetch("source_id") })
    end

    current_catalog = @catalog_store.read
    return held(draw, "catalog_changed_before_provider") unless current_catalog && current_catalog["snapshot_id"] == catalog["snapshot_id"]

    provider_result = @provider.propose(
      question: question,
      sources: model_sources,
      source_catalog: catalog,
      automation_policy_id: automation_policy_id,
      scanner_path: scanner_path
    )
    unless provider_result.draft_generated?
      return held(draw, provider_result.error_code || "research_provider_held", provider_result.source_ids,
        provider_result.finding_codes)
    end

    run_id = "episode-run-#{SecureRandom.hex(16)}"
    draft = provider_result.draft
    record = {
      "schema_version" => "1.0",
      "run_id" => run_id,
      "status" => "draft_requires_human_review",
      "catalog_snapshot_id" => draw.snapshot_id,
      "draw_id" => draw.draw_id,
      "seed" => draw.seed,
      "filters" => draw.filters,
      "limit" => draw.limit,
      "selected_source_ids" => provider_result.source_ids,
      "alternate_source_ids" => draw.alternates.map { |source| source.fetch("source_id") },
      "question" => question,
      "question_sha256" => Digest::SHA256.hexdigest(question.b),
      "draft" => draft,
      "result_sha256" => Digest::SHA256.hexdigest(JSON.generate(draft)),
      "source_review_policy_id" => automation_policy_id,
      "provider" => EpisodeAgyProvider.enabled? ? "agy_cli" : "loopback_local",
      "model" => EpisodeAgyProvider.enabled? ? EpisodeAgyProvider.model_label : PipelineConfigService.llm_model,
      "created_at" => @clock.call.utc.iso8601,
      "review" => nil
    }
    return held(draw, "research_run_store_failed", provider_result.source_ids) unless @run_store.write(record)

    Result.new(status: "draft_requires_human_review", draw: draw, run_id: run_id,
      error_code: nil, finding_codes: [].freeze)
  rescue StandardError
    held(nil, "episode_workbench_failed")
  end

  def review(run_id:, expected_result_sha256:, decision:)
    return false unless %w[develop hold].include?(decision)

    @run_store.review(run_id: run_id, expected_result_sha256: expected_result_sha256, decision: decision, reviewed_at: @clock.call)
  rescue StandardError
    false
  end

  private

  def valid_question?(question)
    question.is_a?(String) && !question.strip.empty? && question.bytesize <= MAX_QUESTION_BYTES
  end

  def requested_kinds_supported?(filters)
    return false unless filters.is_a?(Hash)

    kinds = Array(filters["kinds"]).reject { |kind| kind == "" }
    kinds.all? do |kind|
      kind.is_a?(String) && EpisodeSourceContentService::ALLOWED_KINDS.include?(kind)
    end
  end

  def normalized_kinds(filters)
    kinds = Array(filters["kinds"]).reject(&:empty?).uniq.sort
    kinds.empty? ? EpisodeSourceContentService::ALLOWED_KINDS : kinds
  end

  def held(draw, error_code, source_ids = [], finding_codes = [])
    Result.new(status: "held", draw: draw, run_id: nil, error_code: error_code,
      finding_codes: finding_codes.freeze)
  end
end
