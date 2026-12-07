# frozen_string_literal: true

require "digest"
require "json"
require "unicode_normalize/normalize"
require_relative "episode_automated_source_review_service"
require_relative "episode_config"

class EpisodeClaimEvidenceVerificationService
  POLICY_ID = EpisodeConfig::POLICIES.fetch(:claim_verification)
  SERIES_SLUG = EpisodeConfig::SERIES_SLUG
  FACTUAL_KINDS = %w[source_fact speaker_statement interviewer_statement host_statement author_claim].freeze
  AUTHORIAL_KINDS = %w[author_claim host_statement].freeze
  MAX_EVIDENCE_BYTES = 1_000_000

  Result = Data.define(:status, :verified_claim_ids, :error_codes, :evidence_sha256) do
    def clear? = status == "automated_claim_evidence_clear"
  end

  def verify(package:, source_catalog:, source_inputs:)
    errors = []
    errors << "wrong_series" unless package.is_a?(Hash) && package.dig("series", "slug") == SERIES_SLUG
    errors << "catalog_snapshot_changed" unless package.is_a?(Hash) &&
      package.dig("query", "corpus_snapshot") == source_catalog&.fetch("snapshot_id", nil)
    errors << "source_inputs_unavailable" unless source_inputs.is_a?(Array) && source_inputs.any?
    errors << "required_artifacts_missing" unless required_artifacts(package).map { |artifact| artifact["kind"] }.sort == %w[article episode_script]
    return held(errors) unless errors.empty?

    errors.concat(artifact_integrity_errors(package))
    return held(errors) unless errors.empty?

    inputs = source_inputs.to_h do |item|
      source = item.is_a?(Hash) ? item["source"] : nil
      [source.is_a?(Hash) ? source["source_id"] : nil, item]
    end
    errors << "source_input_identity_invalid" if inputs.key?(nil) || inputs.length != source_inputs.length

    catalog_sources = source_catalog.fetch("sources", []).index_by { |entry| entry["source_id"] }
    package.fetch("sources").each do |package_source|
      source_id = package_source.fetch("source_id")
      input = inputs[source_id]
      catalog_source = catalog_sources[source_id]
      errors << "source_input_missing" unless input
      errors << "source_catalog_mismatch" unless catalog_source && source_identity_matches?(package_source, catalog_source)
      errors << "source_input_identity_mismatch" unless input && source_identity_matches?(package_source, input["source"])
      errors << "source_review_provenance_mismatch" unless source_review_matches?(package_source, input)
      errors << "source_not_eligible" unless eligible_source?(catalog_source)
      errors << "source_content_not_reviewed" unless clear_source_input?(input)
    end
    return held(errors) unless errors.empty?

    verified_claim_ids = []
    package.fetch("claims").each do |claim|
      if claim["kind"] == "interpretation"
        errors << "interpretation_verification_invalid" unless claim["verification"] == "not_applicable"
        next
      end

      unless FACTUAL_KINDS.include?(claim["kind"])
        errors << "claim_kind_not_verifiable"
        next
      end

      evidence = Array(claim["evidence"])
      if evidence.empty?
        errors << "claim_evidence_missing"
        next
      end

      cited = evidence.filter_map do |reference|
        input = inputs[reference["source_id"]]
        next unless input && Array(input.dig("source", "evidence_locators")).include?(reference["locator"])

        input
      end
      if cited.length != evidence.length
        errors << "claim_evidence_locator_invalid"
        next
      end

      claim_text = normalized(claim["text"])
      if claim_text.empty? || claim_text.bytesize > MAX_EVIDENCE_BYTES
        errors << "claim_not_verbatim_in_evidence"
        next
      end

      authorial_or_criteria = AUTHORIAL_KINDS.include?(claim["kind"]) || !claim["what_would_verify"].to_s.strip.empty?
      unless authorial_or_criteria
        unless cited.any? { |input| normalized(evidence_text(input)).include?(claim_text) }
          errors << "claim_not_verbatim_in_evidence"
          next
        end
        unless required_artifacts(package).all? { |artifact| normalized(artifact["content"]).include?(claim_text) }
          errors << "claim_not_verbatim_in_artifacts"
          next
        end
      end

      verified_claim_ids << claim.fetch("claim_id")
    end

    evidence_sha256 = evidence_digest(package, inputs, verified_claim_ids)
    return held(errors, verified_claim_ids, evidence_sha256) unless errors.empty?

    Result.new("automated_claim_evidence_clear", verified_claim_ids.freeze, [].freeze, evidence_sha256)
  rescue KeyError, JSON::GeneratorError, NoMethodError
    held(["claim_evidence_verification_failed"])
  end

  private

  def source_identity_matches?(package_source, catalog_source)
    %w[source_id kind canonical_url visibility rights consent].all? do |key|
      package_source[key] == catalog_source[key]
    end && catalog_source["eligibility"] == "approved"
  end

  def eligible_source?(source)
    source.is_a?(Hash) && source["visibility"] == "public" && source["eligibility"] == "approved" &&
      %w[cleared not_applicable].include?(source["rights"]) &&
      %w[confirmed not_applicable].include?(source["consent"]) &&
      (!%w[interview public_video].include?(source["kind"]) || source["consent"] == "confirmed")
  end

  def clear_source_input?(input)
    return false unless input.is_a?(Hash) && input["content"].is_a?(String)
    return false if input["content"].bytesize > MAX_EVIDENCE_BYTES

    source = input["source"]
    digest = Digest::SHA256.hexdigest(input["content"].b)
    screen = source.is_a?(Hash) ? source["source_screen"] : nil
    return false unless screen.is_a?(Hash) && screen["status"] == "clear" && screen["content_sha256"] == digest

    review_key = screen["reviewer_kind"] == "automated" ? "automated_review" : "human_review"
    review = input[review_key]
    return false unless review.is_a?(Hash) && review["status"] == "clear" && review["content_sha256"] == digest &&
      review["reviewer_kind"] == screen["reviewer_kind"]

    return review["policy_ids"] == [EpisodeAutomatedSourceReviewService::POLICY_ID] if screen["reviewer_kind"] == "automated"

    screen["reviewer_kind"] == "human"
  end

  def source_review_matches?(package_source, input)
    return false unless input.is_a?(Hash)

    package_screen = package_source["source_screen"]
    input_screen = input.dig("source", "source_screen")
    return false unless package_screen.is_a?(Hash) && input_screen.is_a?(Hash)

    %w[status reviewer_kind content_sha256 policy_ids].all? do |key|
      package_screen[key] == input_screen[key]
    end
  end

  def required_artifacts(package)
    Array(package["artifacts"]).select do |artifact|
      artifact.is_a?(Hash) && %w[article episode_script].include?(artifact["kind"]) && artifact["content"].is_a?(String)
    end
  end

  def artifact_integrity_errors(package)
    disclosure = package.dig("release", "ai_disclosure").to_s
    required_artifacts(package).filter_map do |artifact|
      content = artifact["content"]
      next "artifact_hash_mismatch" unless content.is_a?(String) &&
        Digest::SHA256.hexdigest(content.b) == artifact["sha256"]
      next "artifact_disclosure_missing" unless content.include?(disclosure)
    end
  end

  def normalized(text)
    return "" unless text.is_a?(String)

    text.unicode_normalize(:nfc).gsub(/\s+/, " ").strip
  end

  def evidence_text(input)
    text = input.fetch("content")
    source = input.fetch("source")
    return text unless source["kind"] == "github_file"

    text = text.lines.map { |line| line.sub(/\AL\d+:\s*/, "") }.join
    return text unless source["canonical_url"].to_s.match?(/\.html(?:#|\z)/i)

    text.gsub(/<[^>]*>/, " ")
  end

  def evidence_digest(package, inputs, claim_ids)
    sources = inputs.sort_by { |source_id, _| source_id.to_s }.map do |source_id, input|
      [source_id, input.dig("source", "source_screen", "content_sha256")]
    end
    Digest::SHA256.hexdigest(JSON.generate(
      policy_id: POLICY_ID,
      package_sha256: Digest::SHA256.hexdigest(JSON.generate(package)),
      sources: sources,
      verified_claim_ids: claim_ids.sort
    ))
  end

  def held(codes, verified_claim_ids = [], evidence_sha256 = nil)
    Result.new("held", verified_claim_ids.uniq.sort.freeze, codes.uniq.sort.freeze, evidence_sha256)
  end
end
