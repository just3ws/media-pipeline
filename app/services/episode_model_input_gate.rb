# frozen_string_literal: true

require "digest"
require "json"
require "json_schemer"
require_relative "episode_artifact_screen_service"
require_relative "pipeline_config_service"
require_relative "episode_package_contract"
require_relative "episode_source_content_store"

class EpisodeModelInputGate
  CATALOG_SCHEMA_PATH = EpisodePackageContract::SOURCE_CATALOG_SCHEMA_PATH
  CLEAR_RIGHTS = %w[cleared not_applicable].freeze
  CLEAR_CONSENT = %w[confirmed not_applicable].freeze

  Result = Data.define(:status, :error_code, :finding_codes) do
    def ready? = status == "ready_for_model_input"
    def privacy_clearance? = false
  end

  class << self
    def with_model_input(source:, source_catalog:, human_review:, content:, automated_review: nil,
      automation_policy_id: nil, scanner_path: PipelineConfigService.public_surface_scanner_path)
      error = source_error(source, source_catalog, human_review, automated_review, automation_policy_id, content)
      return result("held", error_code: error) if error

      screening = EpisodeArtifactScreenService.screen(content, scanner_path: scanner_path)
      return result("held", error_code: screening.error_code || "source_screen_review_required",
        finding_codes: screening.findings.map { |finding| finding.fetch("detector") }) if screening.status != "no_patterns_detected"

      yield content
      result("ready_for_model_input")
    end

    private

    def source_error(source, catalog, human_review, automated_review, automation_policy_id, content)
      return "invalid_source" unless source.is_a?(Hash)
      return "invalid_content" unless content.is_a?(String) && !content.empty?
      return "source_not_catalog_approved" unless catalog_approves?(source, catalog)
      return "source_rights_or_consent_unresolved" unless rights_and_consent_clear?(source)
      return nil if human_review_matches?(source, human_review, content)
      return nil if automated_review_matches?(source, automated_review, automation_policy_id, content)

      automation_policy_id ? "automated_source_review_required" : "human_source_review_required"
    end

    def catalog_approves?(source, catalog)
      return false unless catalog.is_a?(Hash) && catalog_schemer.validate(catalog).none?

      entries = catalog.fetch("sources")
      return false unless entries.map { |entry| entry["source_id"] }.uniq.length == entries.length

      entry = entries.find { |candidate| candidate["source_id"] == source["source_id"] }
      entry && entry["eligibility"] == "approved" && entry["visibility"] == "public" &&
        source["visibility"] == "public" && entry["visibility"] == source["visibility"] &&
        entry["source_id"] == source["source_id"] && entry["canonical_url"] == source["canonical_url"] &&
        entry["kind"] == source["kind"] && entry["rights"] == source["rights"] && entry["consent"] == source["consent"]
    rescue JSON::ParserError, SystemCallError
      false
    end

    def rights_and_consent_clear?(source)
      return false unless CLEAR_RIGHTS.include?(source["rights"]) && CLEAR_CONSENT.include?(source["consent"])
      return false if source["kind"] == "interview" && source["consent"] != "confirmed"

      true
    end

    def human_review_matches?(source, review, content)
      return false unless review.is_a?(Hash)
      return false unless review["source_id"] == source["source_id"] && review["status"] == "clear" && review["reviewer_kind"] == "human"
      content_sha256 = Digest::SHA256.hexdigest(content.b)
      return false unless review["content_sha256"] == content_sha256
      return false unless review["reviewed_at"].is_a?(String) && review["policy_ids"].is_a?(Array) && !review["policy_ids"].empty?
      return false unless source.dig("source_screen", "status") == "clear" && source.dig("source_screen", "reviewer_kind") == "human"
      return false unless source.dig("source_screen", "content_sha256") == content_sha256

      true
    end

    def automated_review_matches?(source, review, policy_id, content)
      return false unless policy_id == EpisodeSourceContentStore::AUTOMATED_REVIEW_POLICY_ID
      return false unless review.is_a?(Hash) && review["source_id"] == source["source_id"] &&
        review["status"] == "clear" && review["reviewer_kind"] == "automated"
      return false unless review["reviewer_id"] == "episode_local_content_policy" &&
        review["provider"] == "loopback_local" && review["model"].is_a?(String)
      return false unless review["policy_ids"] == [policy_id] && review["finding_codes"] == ["no_material_risk"]
      content_sha256 = Digest::SHA256.hexdigest(content.b)
      return false unless review["content_sha256"] == content_sha256 && review["reviewed_at"].is_a?(String)
      return false unless source.dig("source_screen", "status") == "clear" &&
        source.dig("source_screen", "reviewer_kind") == "automated" &&
        source.dig("source_screen", "reviewer_id") == "episode_local_content_policy"
      return false unless source.dig("source_screen", "policy_ids") == [policy_id] &&
        source.dig("source_screen", "content_sha256") == content_sha256

      true
    end

    def catalog_schemer
      @catalog_schemer ||= JSONSchemer.schema(JSON.parse(File.read(CATALOG_SCHEMA_PATH)))
    end

    def result(status, error_code: nil, finding_codes: [])
      Result.new(status: status, error_code: error_code, finding_codes: finding_codes.freeze)
    end
  end
end
