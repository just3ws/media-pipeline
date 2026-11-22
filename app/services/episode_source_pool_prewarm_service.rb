# frozen_string_literal: true

require_relative "episode_source_catalog_store"
require_relative "pipeline_config_service"
require_relative "episode_source_content_store"
require_relative "episode_source_content_service"
require_relative "episode_automated_source_review_service"

# Bounded pre-warmer for Ramblin' & AImblin' automated source review.
# Retrieves and screens approved public article sources that do not yet have an
# exact-hash automated review, returning redacted counts only.
class EpisodeSourcePoolPrewarmService
  DEFAULT_LIMIT = 5
  MAX_LIMIT = 20

  Result = Data.define(:checked, :cleared, :held, :skipped, :error_code)

  def initialize(
    catalog_store: EpisodeSourceCatalogStore,
    content_store: EpisodeSourceContentStore.new,
    content_service: EpisodeSourceContentService.new,
    reviewer: EpisodeAutomatedSourceReviewService.new
  )
    @catalog_store = catalog_store
    @content_store = content_store
    @content_service = content_service
    @reviewer = reviewer
  end

  def prewarm(limit: DEFAULT_LIMIT, scanner_path: PipelineConfigService.public_surface_scanner_path)
    bounded = [[limit.to_i, 1].max, MAX_LIMIT].min
    catalog = @catalog_store.respond_to?(:call) ? @catalog_store.call : @catalog_store.read
    return Result.new(0, 0, 0, 0, "source_catalog_unavailable") unless catalog.is_a?(Hash)

    candidates = Array(catalog["sources"]).select { |source| eligible_article?(source) }
    checked = 0
    cleared = 0
    held = 0
    skipped = 0

    candidates.each do |source|
      break if checked >= bounded

      source_id = source.fetch("source_id")
      if already_reviewed?(source_id, source)
        skipped += 1
        next
      end

      checked += 1
      retrieved = @content_service.retrieve(source_id: source_id, catalog: catalog, scanner_path: scanner_path)
      unless retrieved.stored?
        held += 1
        next
      end

      review = @reviewer.review(
        source_id: source_id,
        expected_content_sha256: retrieved.content_sha256,
        scanner_path: scanner_path
      )
      review.clear? ? cleared += 1 : held += 1
    end

    Result.new(checked, cleared, held, skipped, nil)
  end

  private

  def eligible_article?(source)
    source.is_a?(Hash) &&
      source["kind"] == "article" &&
      source["eligibility"] == "approved" &&
      source["visibility"] == "public" &&
      %w[cleared not_applicable].include?(source["rights"]) &&
      %w[confirmed not_applicable].include?(source["consent"])
  end

  def already_reviewed?(source_id, source)
    record = @content_store.read(source_id)
    return false unless record.is_a?(Hash)
    return false unless record["canonical_url"] == source["canonical_url"] &&
      record["content_revision"] == source["content_revision"]

    automated = record["automated_review"]
    automated.is_a?(Hash) &&
      automated["policy_id"] == EpisodeAutomatedSourceReviewService::POLICY_ID &&
      automated["content_sha256"] == record["content_sha256"] &&
      %w[clear held].include?(automated["status"])
  end
end
