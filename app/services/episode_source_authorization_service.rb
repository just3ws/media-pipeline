# frozen_string_literal: true

require "json"
require "time"
require "uri"
require_relative "episode_source_catalog_snapshot"
require_relative "episode_source_catalog_store"

class EpisodeSourceAuthorizationService
  POLICY_ID = "mike-hall-public-just3ws-article-source-permission-v1"
  AUTHORIZED_BY = "mike_hall_user_direction"
  SITE_HOST = "www.just3ws.com"
  ARTICLE_PATH = %r{\A/(?:19|20)\d{2}/\d{2}/\d{2}/[^/]+/?\z}

  Result = Data.define(:status, :authorized_count, :snapshot_id, :error_code) do
    def changed? = status == "authorized"
  end

  class << self
    def authorize_public_articles(expected_snapshot_id:, store: EpisodeSourceCatalogStore, authorized_at: Time.now.utc)
      return result("held", error_code: "invalid_snapshot") unless expected_snapshot_id.is_a?(String) && !expected_snapshot_id.empty?

      store.update do |catalog|
        next [nil, result("held", error_code: "source_catalog_unavailable")] unless catalog
        next [nil, result("held", snapshot_id: catalog["snapshot_id"], error_code: "stale_catalog_snapshot")] unless
          catalog["snapshot_id"] == expected_snapshot_id

        updated = JSON.parse(JSON.generate(catalog))
        count = updated.fetch("sources").count do |source|
          next false unless first_party_article_candidate?(source)

          source.merge!(
            "eligibility" => "approved",
            "rights" => "cleared",
            "approved_by" => AUTHORIZED_BY,
            "approved_at" => authorized_at.utc.iso8601,
            "approval_policy_ids" => [POLICY_ID]
          )
          true
        end
        next [nil, result("no_changes", snapshot_id: catalog["snapshot_id"])] if count.zero?

        updated["snapshot_id"] = EpisodeSourceCatalogSnapshot.id(updated.fetch("sources"))
        [updated, result("authorized", authorized_count: count, snapshot_id: updated["snapshot_id"])]
      end
    rescue StandardError
      result("held", error_code: "source_authorization_failed")
    end

    private

    def first_party_article_candidate?(source)
      return false unless source["kind"] == "article" && source["eligibility"] == "candidate" &&
        source["visibility"] == "public" && source["rights"] == "pending" && source["consent"] == "not_applicable"

      uri = URI.parse(source["canonical_url"].to_s)
      uri.scheme == "https" && uri.host == SITE_HOST && uri.port == 443 && uri.userinfo.nil? &&
        uri.query.nil? && uri.fragment.nil? && uri.path.match?(ARTICLE_PATH)
    rescue URI::InvalidURIError
      false
    end

    def result(status, authorized_count: 0, snapshot_id: nil, error_code: nil)
      Result.new(status, authorized_count, snapshot_id, error_code)
    end
  end
end
