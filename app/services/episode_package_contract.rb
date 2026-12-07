# frozen_string_literal: true

require "digest"
require "json"
require "json_schemer"

class EpisodePackageContract
  MAX_PACKAGE_BYTES = 5_000_000
  CLAIM_VERIFICATION_POLICY_ID = "ramblin-aimblin-verbatim-claims-v1"
  ARTIFACT_REVIEW_POLICY_ID = "ramblin-aimblin-artifact-review-v1"
  SCHEMA_PATH = File.expand_path("../../docs/schemas/episode-package.v1.schema.json", __dir__)
  SOURCE_CATALOG_SCHEMA_PATH = File.expand_path("../../docs/schemas/episode-source-catalog.v1.schema.json", __dir__)
  SAFE_SCHEMA_ERROR_CODES = %w[
    additionalProperties anyOf const contains dependentRequired enum format if maxItems maxLength
    maxProperties minItems minLength minProperties multipleOf not oneOf pattern propertyNames
    required type uniqueItems
  ].freeze

  Result = Data.define(:valid, :error_codes) do
    def valid? = valid
  end

  class << self
    def validate(input, release_ready: false, source_catalog: nil, automated_release: false)
      serialized = serialize(input)
      return result(["invalid_input"]) unless serialized
      return result(["input_too_large"]) if serialized.bytesize > MAX_PACKAGE_BYTES

      package = JSON.parse(serialized)
      errors = schema_errors(package)
      if errors.empty?
        errors.concat(package_integrity_errors(package))
        errors.concat(release_review_errors(package, automated_release: automated_release)) if release_ready
        errors.concat(source_catalog_errors(package, source_catalog)) if release_ready
        errors.concat(automated_release_errors(package)) if release_ready && automated_release
      end
      errors << "release_not_approved" if release_ready && !approved_status?(package)

      result(errors)
    rescue JSON::ParserError, JSON::GeneratorError
      result(["invalid_json"])
    end

    private

    def serialize(input)
      case input
      when String then input
      when Hash then JSON.generate(input)
      end
    end

    def schema_errors(package)
      schemer.validate(package).filter_map do |error|
        code = error.is_a?(Hash) ? error["type"].to_s : ""
        SAFE_SCHEMA_ERROR_CODES.include?(code) ? code : "schema_invalid"
      end
    end

    def package_integrity_errors(package)
      return [] unless package.is_a?(Hash)

      sources = Array(package["sources"])
      source_ids = sources.filter_map do |source|
        source["source_id"] if source.is_a?(Hash)
      end
      errors = []
      errors << "duplicate_source_id" if source_ids.uniq.length != source_ids.length
      claim_ids = Array(package["claims"]).filter_map { |claim| claim["claim_id"] if claim.is_a?(Hash) }
      errors << "duplicate_claim_id" if claim_ids.uniq.length != claim_ids.length
      errors.concat(artifact_content_errors(package))
      errors << "artifact_claim_reference_missing" if required_claim_references_missing?(package)

      unknown_evidence = Array(package["claims"]).any? do |claim|
        next false unless claim.is_a?(Hash)

        Array(claim["evidence"]).any? do |evidence|
          evidence.is_a?(Hash) && !source_ids.include?(evidence["source_id"])
        end
      end
      invalid_evidence_locator = Array(package["claims"]).any? do |claim|
        next false unless claim.is_a?(Hash)

        Array(claim["evidence"]).any? do |evidence|
          next false unless evidence.is_a?(Hash)

          source = sources.find { |candidate| candidate["source_id"] == evidence["source_id"] }
          next false unless source.is_a?(Hash)

          permitted = Array(source && source["evidence_locators"])
          permitted << source.dig("locator", "value")
          !permitted.include?(evidence["locator"])
        end
      end

      unknown_storyboard_source = Array(package["storyboard"]).any? do |beat|
        beat.is_a?(Hash) && !source_ids.include?(beat["asset_source_id"])
      end
      unknown_tmi_source = Array(package.dig("reviews", "privacy").is_a?(Hash) ? package.dig("reviews", "privacy")["tmi_dispositions"] : nil).any? do |disposition|
        disposition.is_a?(Hash) && !source_ids.include?(disposition["source_id"])
      end
      errors << "unknown_evidence_source" if unknown_evidence
      errors << "invalid_evidence_locator" if invalid_evidence_locator
      errors << "unknown_source_reference" if unknown_storyboard_source || unknown_tmi_source
      errors
    end

    def artifact_content_errors(package)
      Array(package["artifacts"]).filter_map do |artifact|
        next unless artifact.is_a?(Hash)
        next unless %w[article episode_script].include?(artifact["kind"])

        content = artifact["content"]
        next "artifact_content_hash_mismatch" unless content.is_a?(String)
        next "artifact_content_hash_mismatch" unless Digest::SHA256.hexdigest(content.b) == artifact["sha256"]
        next "artifact_disclosure_missing" unless content.include?(package.dig("release", "ai_disclosure").to_s)
      end
    end

    def required_claim_references_missing?(package)
      claims = Array(package["claims"]).select { |claim| claim.is_a?(Hash) }
      required_artifacts = Array(package["artifacts"]).select do |artifact|
        artifact.is_a?(Hash) && %w[article episode_script].include?(artifact["kind"])
      end
      sources = Array(package["sources"]).select { |source| source.is_a?(Hash) }.index_by { |source| source["source_id"] }
      return false if claims.empty? || required_artifacts.empty?

      required_artifacts.any? do |artifact|
        content = artifact["content"]
        !content.is_a?(String) || claims.any? do |claim|
          next true unless content.include?("[Claim: #{claim["claim_id"]}]")

          Array(claim["evidence"]).any? do |evidence|
            source = sources[evidence["source_id"]]
            !source || !content.include?(source["canonical_url"].to_s) || !content.include?(evidence["locator"].to_s)
          end
        end
      end
    end

    def release_review_errors(package, automated_release: false)
      sources_by_id = Array(package["sources"]).to_h { |source| [source["source_id"], source] }
      missing_interview_consent = sources_by_id.values.any? do |source|
        source["kind"] == "interview" && source["consent"] != "confirmed"
      end
      missing_storyboard_consent = Array(package["storyboard"]).any? do |beat|
        source = sources_by_id[beat["asset_source_id"]]
        source && source["kind"] == "interview" && beat["consent"] != "confirmed"
      end

      errors = []
      errors << "interview_consent_required" if missing_interview_consent
      errors << "storyboard_consent_required" if missing_storyboard_consent
      errors << "claim_unverified" if Array(package["claims"]).any? do |claim|
        next false unless claim.is_a?(Hash)

        if claim["kind"] == "interpretation"
          claim["verification"] != "not_applicable"
        else
          review = claim["verification_review"]
          !%w[verified author_perspective].include?(claim["verification"]) || !review.is_a?(Hash) ||
            review["status"] != "clear" || review["reviewer_kind"] != expected_reviewer_kind(automated_release)
        end
      end
      privacy_review = package.dig("reviews", "privacy")
      rights_review = package.dig("reviews", "rights")
      editorial_review = package.dig("reviews", "editorial")
      errors << "privacy_review_pending" unless clear_review?(privacy_review, automated_release)
      errors << "rights_review_pending" unless clear_review?(rights_review, automated_release)
      errors << "editorial_review_pending" unless editorial_review.is_a?(Hash) &&
        editorial_review["status"] == "approved" &&
        editorial_review["reviewer_kind"] == expected_reviewer_kind(automated_release)
      errors << "artifact_privacy_review_pending" if Array(package["artifacts"]).any? do |artifact|
        next false unless %w[article episode_script].include?(artifact["kind"])

        !clear_review?(artifact["screen"], automated_release) ||
          (automated_release && artifact.dig("screen", "content_sha256") != artifact["sha256"])
      end
      errors
    end

    def clear_review?(review, automated_release)
      review.is_a?(Hash) && review["status"] == "clear" &&
        review["reviewer_kind"] == expected_reviewer_kind(automated_release)
    end

    def expected_reviewer_kind(automated_release)
      automated_release ? "automated" : "human"
    end

    def automated_release_errors(package)
      return ["automated_release_wrong_target"] unless package.dig("series", "slug") == "ramblin-aimblin"

      errors = []
      errors << "automated_claim_policy_missing" if Array(package["claims"]).any? do |claim|
        next false if claim["kind"] == "interpretation"

        review = claim["verification_review"]
        !review.is_a?(Hash) || review["policy_ids"] != [CLAIM_VERIFICATION_POLICY_ID] ||
          !valid_sha256?(review["evidence_sha256"])
      end
      privacy = package.dig("reviews", "privacy")
      rights = package.dig("reviews", "rights")
      editorial = package.dig("reviews", "editorial")
      errors << "automated_privacy_policy_missing" unless privacy.is_a?(Hash) &&
        privacy["policy_ids"] == [ARTIFACT_REVIEW_POLICY_ID]
      errors << "automated_rights_policy_missing" unless rights.is_a?(Hash) &&
        rights["policy_ids"] == ["ramblin-aimblin-rights-v1"]
      errors << "automated_editorial_policy_missing" unless editorial.is_a?(Hash) &&
        editorial["policy_ids"] == ["ramblin-aimblin-editorial-v1"]
      errors << "automated_artifact_policy_missing" if Array(package["artifacts"]).any? do |artifact|
        next false unless %w[article episode_script].include?(artifact["kind"])

        artifact.dig("screen", "policy_ids") != [ARTIFACT_REVIEW_POLICY_ID] ||
          artifact.dig("screen", "content_sha256") != artifact["sha256"]
      end
      errors
    end

    def valid_sha256?(value)
      value.is_a?(String) && value.match?(/\A[a-f0-9]{64}\z/)
    end

    def source_catalog_errors(package, catalog)
      return ["source_catalog_unavailable"] unless valid_catalog_shape?(catalog)
      return ["catalog_snapshot_changed"] unless package.dig("query", "corpus_snapshot") == catalog["snapshot_id"]

      entries = catalog.fetch("sources")
      catalog_ids = entries.filter_map { |entry| entry["source_id"] if entry.is_a?(Hash) }
      errors = []
      errors << "source_catalog_duplicate_id" if catalog_ids.uniq.length != catalog_ids.length
      entries_by_id = entries.filter_map do |entry|
        [entry["source_id"], entry] if entry.is_a?(Hash)
      end.to_h

      Array(package["sources"]).each do |source|
        entry = entries_by_id[source["source_id"]]
        unless entry
          errors << "source_not_in_catalog"
          next
        end

        matching_identity = entry["canonical_url"] == source["canonical_url"] && entry["kind"] == source["kind"]
        matching_review = entry["visibility"] == source["visibility"] && entry["rights"] == source["rights"] &&
          entry["consent"] == source["consent"]
        errors << "source_catalog_mismatch" unless matching_identity && matching_review
        errors << "source_not_public" unless entry["visibility"] == "public"
        errors << "source_not_approved" unless entry["eligibility"] == "approved"
      end
      errors
    end

    def valid_catalog_shape?(catalog)
      catalog.is_a?(Hash) && source_catalog_schemer.validate(catalog).none?
    rescue JSON::ParserError, SystemCallError
      false
    end

    def source_catalog_schemer
      @source_catalog_schemer ||= JSONSchemer.schema(JSON.parse(File.read(SOURCE_CATALOG_SCHEMA_PATH)))
    end

    def approved_status?(package)
      return false unless package.is_a?(Hash)

      release = package["release"]
      release.is_a?(Hash) && %w[approved staged].include?(release["status"])
    end

    def result(error_codes)
      codes = error_codes.uniq.sort.freeze
      Result.new(valid: codes.empty?, error_codes: codes)
    end

    def schemer
      @schemer ||= JSONSchemer.schema(JSON.parse(File.read(SCHEMA_PATH)))
    end
  end
end
