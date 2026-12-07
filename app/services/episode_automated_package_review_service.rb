# frozen_string_literal: true

require "digest"
require_relative "episode_automated_artifact_review_service"
require_relative "pipeline_config_service"
require_relative "episode_claim_evidence_verification_service"
require_relative "episode_package_contract"
require_relative "episode_package_draft_store"
require_relative "episode_source_catalog_store"
require_relative "episode_source_content_service"

class EpisodeAutomatedPackageReviewService
  POLICY_ID = EpisodePackageDraftStore::AUTOMATED_RELEASE_POLICY_ID

  Result = Data.define(:status, :package_id, :package_sha256, :error_codes) do
    def approved? = status == "approved_for_render"
  end

  def initialize(
    package_store: EpisodePackageDraftStore.new,
    catalog_store: EpisodeSourceCatalogStore,
    content_service: EpisodeSourceContentService.new,
    claim_verifier: EpisodeClaimEvidenceVerificationService.new,
    artifact_reviewer: EpisodeAutomatedArtifactReviewService.new,
    clock: -> { Time.now.utc }
  )
    @package_store = package_store
    @catalog_store = catalog_store
    @content_service = content_service
    @claim_verifier = claim_verifier
    @artifact_reviewer = artifact_reviewer
    @clock = clock
  end

  def approve_for_render(package_id:, expected_package_sha256:, scanner_path: PipelineConfigService.public_surface_scanner_path)
    record = @package_store.read(package_id)
    return held(package_id, "package_unavailable") unless record
    return held(package_id, "package_not_selected_for_fact_check") unless record["status"] == "selected_for_fact_check"
    return held(package_id, "stale_package_hash") unless record["package_sha256"] == expected_package_sha256

    package = record.fetch("package")
    return held(package_id, "wrong_series") unless package.dig("series", "slug") == "ramblin-aimblin"
    candidate_validation = EpisodePackageContract.validate(package)
    return held(package_id, *candidate_validation.error_codes) unless candidate_validation.valid?

    catalog = read_catalog
    return held(package_id, "source_catalog_unavailable") unless catalog
    return held(package_id, "catalog_snapshot_changed") unless package.dig("query", "corpus_snapshot") == catalog["snapshot_id"]

    source_inputs = package.fetch("sources").map do |source|
      @content_service.autonomous_model_input_record(
        source_id: source.fetch("source_id"), catalog: catalog, scanner_path: scanner_path
      )
    end
    return held(package_id, "source_content_review_required") if source_inputs.any?(&:nil?)

    claim_result = @claim_verifier.verify(package: package, source_catalog: catalog, source_inputs: source_inputs)
    return held(package_id, *claim_result.error_codes) unless claim_result.clear?

    editorial_errors = storyboard_errors(package)
    return held(package_id, *editorial_errors) unless editorial_errors.empty?

    artifact_reviews = review_artifacts(package, scanner_path)
    return held(package_id, *artifact_reviews.fetch(:errors)) unless artifact_reviews.fetch(:errors).empty?

    current_record = @package_store.read(package_id)
    return held(package_id, "package_changed_during_review") unless current_record &&
      current_record["status"] == "selected_for_fact_check" &&
      current_record["package_sha256"] == expected_package_sha256
    current_catalog = read_catalog
    return held(package_id, "catalog_changed_during_review") unless current_catalog &&
      current_catalog["snapshot_id"] == catalog["snapshot_id"]

    claim_attestation = {
      "status" => claim_result.status,
      "policy_id" => EpisodeClaimEvidenceVerificationService::POLICY_ID,
      "verified_claim_ids" => claim_result.verified_claim_ids,
      "evidence_sha256" => claim_result.evidence_sha256
    }
    saved = @package_store.automated_approve_for_render(
      package_id: package_id,
      expected_package_sha256: expected_package_sha256,
      source_catalog: current_catalog,
      claim_verification: claim_attestation,
      artifact_reviews: artifact_reviews.fetch(:reviews),
      models: artifact_reviews.fetch(:reviews).values.filter_map { |review| review["model"] },
      reviewed_at: @clock.call,
      policy_id: POLICY_ID
    )
    return held(package_id, "automated_package_approval_rejected") unless saved

    approved = @package_store.read(package_id)
    Result.new("approved_for_render", package_id, approved.fetch("package_sha256"), [].freeze)
  rescue StandardError
    held(package_id, "automated_package_review_failed")
  end

  private

  def read_catalog
    @catalog_store.respond_to?(:call) ? @catalog_store.call : @catalog_store.read
  end

  def review_artifacts(package, scanner_path)
    reviews = {}
    errors = []
    package.fetch("artifacts").each do |artifact|
      next unless %w[article episode_script].include?(artifact["kind"])

      result = @artifact_reviewer.review(
        content: artifact.fetch("content"), artifact_kind: artifact.fetch("kind"),
        expected_content_sha256: artifact.fetch("sha256"), scanner_path: scanner_path
      )
      unless result.clear?
        errors.concat(result.finding_codes)
        next
      end
      reviews[artifact.fetch("kind")] = {
        "status" => result.status, "policy_id" => result.policy_id,
        "content_sha256" => result.content_sha256, "model" => result.model
      }
    end
    errors << "required_artifacts_missing" unless reviews.keys.sort == %w[article episode_script]
    { reviews: reviews, errors: errors.uniq.sort }
  end

  def storyboard_errors(package)
    disclosure = package.dig("release", "ai_disclosure").to_s
    errors = []
    errors << "synthetic_narration_disclosure_missing" unless disclosure.match?(/synthetic (?:narrat(?:or|ion)|model of Mike Hall's voice)|AI[- ](?:generated|assembled) narration/i)
    errors << "storyboard_policy_uncertain" unless package.fetch("storyboard").all? do |beat|
      beat["visual_treatment"] == "original_graphic" &&
        beat["voice_treatment"] == "synthetic_narration" &&
        [true, false].include?(beat["voice_clone"]) && beat["ai_depiction_of_real_person"] == false &&
        beat["speaker_label"].to_s.match?(/AI narrator.*distinct synthetic voice|Mike Hall.*synthetic voice|AI co-host/i) &&
        beat["purpose"].is_a?(String) && beat["what_viewers_see"].is_a?(String) &&
        beat["what_viewers_hear"].is_a?(String) && beat["story_relevance"].is_a?(String)
    end
    errors
  end

  def held(package_id, *codes)
    Result.new("held", package_id, nil, (codes.presence || ["automated_package_review_held"]).uniq.sort.freeze)
  end
end
