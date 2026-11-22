# frozen_string_literal: true

require "digest"
require "time"
require_relative "episode_artifact_screen_service"
require_relative "pipeline_config_service"
require_relative "episode_claim_evidence_verification_service"
require_relative "episode_package_draft_store"
require_relative "episode_source_catalog_store"
require_relative "episode_source_content_service"

class EpisodePackageRevisionService
  SCREEN_POLICY_ID = "public-surface-pattern-scan-v1"

  Result = Data.define(:status, :error_code, :finding_codes) do
    def revised? = status == "revised"
  end

  def initialize(
    store: EpisodePackageDraftStore.new, scanner: EpisodeArtifactScreenService,
    catalog_store: EpisodeSourceCatalogStore, content_service: EpisodeSourceContentService.new,
    claim_verifier: EpisodeClaimEvidenceVerificationService.new, clock: -> { Time.now.utc }
  )
    @store = store
    @scanner = scanner
    @catalog_store = catalog_store
    @content_service = content_service
    @claim_verifier = claim_verifier
    @clock = clock
  end

  def revise(package_id:, expected_package_sha256:, article_content:, script_content:, claim_texts: nil,
    scanner_path: PipelineConfigService.public_surface_scanner_path)
    return held("invalid_revision") unless valid_content?(article_content) && valid_content?(script_content)
    return held("revision_too_large") if article_content.bytesize + script_content.bytesize > EpisodePackageContract::MAX_PACKAGE_BYTES

    record = @store.read(package_id)
    return held("package_unavailable") unless record && record["status"] == "selected_for_fact_check"
    return held("stale_package_hash") unless record["package_sha256"] == expected_package_sha256

    article_screen = screen_artifact(article_content, scanner_path)
    return article_screen if article_screen.is_a?(Result)
    script_screen = screen_artifact(script_content, scanner_path)
    return script_screen if script_screen.is_a?(Result)

    if claim_texts
      package = record.fetch("package").deep_dup
      return held("invalid_claim_revision") unless valid_claim_texts?(package, claim_texts)

      package.fetch("claims").each do |claim|
        next if claim["kind"] == "interpretation"

        claim["text"] = claim_texts.fetch(claim.fetch("claim_id"))
      end
      package.fetch("artifacts").each do |artifact|
        artifact["content"] = artifact["kind"] == "article" ? article_content : script_content
        artifact["sha256"] = Digest::SHA256.hexdigest(artifact["content"].b)
      end
      catalog = read_catalog
      return held("source_catalog_unavailable") unless catalog
      return held("catalog_snapshot_changed") unless package.dig("query", "corpus_snapshot") == catalog["snapshot_id"]

      inputs = package.fetch("sources").map do |source|
        @content_service.autonomous_model_input_record(
          source_id: source.fetch("source_id"), catalog: catalog, scanner_path: scanner_path
        )
      end
      return held("source_content_review_required") if inputs.any?(&:nil?)

      verification = @claim_verifier.verify(package: package, source_catalog: catalog, source_inputs: inputs)
      return held("claim_evidence_verification_failed") unless verification.clear?
    end

    saved = @store.revise_artifacts(
      package_id: package_id, expected_package_sha256: expected_package_sha256,
      article_content: article_content, script_content: script_content,
      article_screen: article_screen, script_screen: script_screen, claim_texts: claim_texts
    )
    return held("stale_or_invalid_revision") unless saved

    Result.new(status: "revised", error_code: nil, finding_codes: [].freeze)
  rescue StandardError
    held("package_revision_failed")
  end

  private

  def valid_content?(content)
    content.is_a?(String) && !content.strip.empty? && content.bytesize <= EpisodeArtifactScreenService::MAX_INPUT_BYTES
  end

  def valid_claim_texts?(package, claim_texts)
    factual_ids = package.fetch("claims").reject { |claim| claim["kind"] == "interpretation" }
      .map { |claim| claim["claim_id"] }.sort
    claim_texts.is_a?(Hash) && claim_texts.keys.sort == factual_ids &&
      claim_texts.values.all? { |text| text.is_a?(String) && text.present? && text.bytesize <= 3000 }
  end

  def read_catalog
    @catalog_store.respond_to?(:call) ? @catalog_store.call : @catalog_store.read
  end

  def screen_artifact(content, scanner_path)
    screening = @scanner.screen(content, scanner_path: scanner_path)
    return hold_screen(screening) unless screening.status == "no_patterns_detected"

    {
      "status" => "clear",
      "reviewer_id" => "public-surface-scanner",
      "reviewer_kind" => "local_rule",
      "reviewed_at" => @clock.call.utc.iso8601,
      "policy_ids" => [SCREEN_POLICY_ID],
      "content_sha256" => Digest::SHA256.hexdigest(content.b)
    }
  end

  def hold_screen(screening)
    Result.new(
      status: "held",
      error_code: screening.error_code || "artifact_screen_review_required",
      finding_codes: screening.findings.map { |finding| finding.fetch("detector") }.freeze
    )
  end

  def held(error_code)
    Result.new(status: "held", error_code: error_code, finding_codes: [].freeze)
  end
end
