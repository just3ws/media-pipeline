# frozen_string_literal: true

require "json"
require "time"
require_relative "episode_source_catalog_snapshot"
require_relative "episode_source_catalog_store"

class EpisodeSourceReviewService
  REVIEWER_ID = "local_operator"
  POLICY_ID = "public-source-review-v1"
  VISIBILITIES = %w[public unlisted private unknown removed].freeze
  RIGHTS = %w[cleared not_applicable pending denied].freeze
  CONSENT = %w[confirmed not_applicable pending denied].freeze
  HOLD_CODES = %w[content_not_public rights_unclear rights_denied consent_unclear consent_denied sensitive_context].freeze

  Result = Data.define(:status, :source_id, :snapshot_id, :error_code) do
    def saved? = status == "saved"
  end

  class << self
    def review(source_id:, expected_snapshot_id:, decision:, visibility:, rights:, consent:, hold_code: nil, reviewed_at: Time.now.utc, store: EpisodeSourceCatalogStore)
      return result("held", source_id: source_id, error_code: "invalid_review") unless valid_input?(source_id, expected_snapshot_id, decision, visibility, rights, consent, hold_code)

      store.update do |catalog|
        next [nil, result("held", source_id: source_id, error_code: "source_catalog_unavailable")] unless catalog
        next [nil, result("held", source_id: source_id, snapshot_id: catalog["snapshot_id"], error_code: "stale_catalog_snapshot")] unless catalog["snapshot_id"] == expected_snapshot_id

        source = catalog.fetch("sources").find { |entry| entry["source_id"] == source_id }
        next [nil, result("held", snapshot_id: catalog["snapshot_id"], error_code: "source_not_found")] unless source
        next [nil, result("held", source_id: source_id, snapshot_id: catalog["snapshot_id"], error_code: "source_not_reviewable")] unless %w[candidate held approved].include?(source["eligibility"])
        if decision == "hold" && !hold_code_matches?(hold_code, visibility, rights, consent)
          next [nil, result("held", source_id: source_id, snapshot_id: catalog["snapshot_id"], error_code: "hold_reason_mismatch")]
        end

        review_fields = {
          "visibility" => visibility,
          "rights" => rights,
          "consent" => consent,
          "reviewed_by" => REVIEWER_ID,
          "reviewed_at" => reviewed_at.utc.iso8601,
          "review_policy_ids" => [POLICY_ID]
        }
        updated = JSON.parse(JSON.generate(catalog))
        reviewed_source = updated.fetch("sources").find { |entry| entry["source_id"] == source_id }
        reviewed_source.merge!(review_fields)

        if decision == "approve"
          unless approval_requirements_met?(reviewed_source)
            next [nil, result("held", source_id: source_id, snapshot_id: catalog["snapshot_id"], error_code: "source_review_requirements_unmet")]
          end

          reviewed_source.merge!(
            "eligibility" => "approved",
            "approved_by" => REVIEWER_ID,
            "approved_at" => reviewed_at.utc.iso8601,
            "approval_policy_ids" => [POLICY_ID]
          )
          reviewed_source.delete("review_hold_code")
        else
          reviewed_source["eligibility"] = "held"
          reviewed_source["review_hold_code"] = hold_code
          %w[approved_by approved_at approval_policy_ids].each { |key| reviewed_source.delete(key) }
        end

        updated["snapshot_id"] = EpisodeSourceCatalogSnapshot.id(updated.fetch("sources"))
        [updated, result("saved", source_id: source_id, snapshot_id: updated["snapshot_id"])]
      end
    rescue StandardError
      result("held", source_id: source_id, error_code: "source_review_persistence_failed")
    end

    private

    def valid_input?(source_id, snapshot_id, decision, visibility, rights, consent, hold_code)
      source_id.is_a?(String) && snapshot_id.is_a?(String) && %w[approve hold].include?(decision) &&
        VISIBILITIES.include?(visibility) && RIGHTS.include?(rights) && CONSENT.include?(consent) &&
        (decision == "approve" ? hold_code.nil? : HOLD_CODES.include?(hold_code))
    end

    def approval_requirements_met?(source)
      source["visibility"] == "public" && RIGHTS.values_at(0, 1).include?(source["rights"]) &&
        CONSENT.values_at(0, 1).include?(source["consent"]) &&
        (!%w[interview public_video].include?(source["kind"]) || source["consent"] == "confirmed") &&
        (%w[interview public_video].include?(source["kind"]) || source["consent"] == "not_applicable")
    end

    def hold_code_matches?(hold_code, visibility, rights, consent)
      related_codes = []
      related_codes << "content_not_public" unless visibility == "public"
      related_codes << (rights == "denied" ? "rights_denied" : "rights_unclear") if %w[pending denied].include?(rights)
      related_codes << (consent == "denied" ? "consent_denied" : "consent_unclear") if %w[pending denied].include?(consent)
      related_codes << "sensitive_context" if related_codes.empty?
      related_codes.include?(hold_code)
    end

    def result(status, source_id: nil, snapshot_id: nil, error_code: nil)
      Result.new(status: status, source_id: source_id, snapshot_id: snapshot_id, error_code: error_code)
    end
  end
end
