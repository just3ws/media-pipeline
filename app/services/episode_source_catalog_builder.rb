# frozen_string_literal: true

require "digest"
require "json"
require "json_schemer"
require "time"
require "uri"
require_relative "episode_source_catalog_snapshot"

class EpisodeSourceCatalogBuilder
  SITE_HOST = "www.just3ws.com"
  OWNER = "just3ws"
  GITHUB_OWNER_POLICY_ID = "mike-hall-public-owned-github-repository-rights-v1"
  GITHUB_OWNER_AUTHORIZED_BY = "mike_hall_user_direction"
  CATALOG_SCHEMA_PATH = File.expand_path("../../docs/schemas/episode-source-catalog.v1.schema.json", __dir__)
  SOURCE_PATHS = [
    [%r{\A/interviews/[^/]+/?\z}, "interview"],
    [%r{\A/videos/[^/]+/?\z}, "public_video"],
    [%r{\A/(?:19|20)\d{2}/\d{2}/\d{2}/[^/]+/?\z}, "article"]
  ].freeze

  Result = Data.define(:catalog, :added_count, :removed_count, :changed_count)

  class << self
    def build(sitemap_urls:, repositories:, previous_catalog: nil, refreshed_at: Time.now.utc)
      validate_previous_catalog!(previous_catalog) if previous_catalog
      previous = Array(previous_catalog.is_a?(Hash) ? previous_catalog["sources"] : nil)
      previous_by_id = previous.to_h { |source| [source.fetch("source_id"), source] }
      discovered = site_sources(sitemap_urls) + github_sources(repositories, authorized_at: refreshed_at)
      discovered_by_id = discovered.to_h { |source| [source.fetch("source_id"), source] }
      previous.select { |source| source["kind"] == "github_file" }.each do |source|
        parent = discovered_by_id[source["parent_source_id"]]
        next unless parent && parent["kind"] == "github_repository" && parent["visibility"] == "public"

        discovered_by_id[source.fetch("source_id")] = source
      end

      added = (discovered_by_id.keys - previous_by_id.keys).length
      removed = 0
      changed = 0
      merged = discovered_by_id.map do |source_id, source|
        old = previous_by_id[source_id]
        next source unless old

        incompatible_revision = old["content_revision"] && source["content_revision"] && old["content_revision"] != source["content_revision"]
        same_source = old["canonical_url"] == source["canonical_url"] && old["kind"] == source["kind"]
        held_review = old["eligibility"] == "held" && old["reviewed_by"] && old["review_hold_code"]
        preserve_review = (old["visibility"] == "public" || held_review) && !incompatible_revision
        # The owner's standing direction covers rights for public repositories
        # under their own GitHub account. Preserve explicit holds and all other
        # source reviews, while allowing this narrow policy to supersede stale
        # pending rights on an unchanged owned repository.
        preserve_review = false if source["kind"] == "github_repository" &&
          old["eligibility"] == "candidate" && old["rights"] == "pending" && !incompatible_revision
        if same_source && preserve_review
          review_fields = %w[
            visibility eligibility rights consent approved_by approved_at approval_policy_ids
            reviewed_by reviewed_at review_policy_ids review_hold_code
          ]
          retained = source.merge(old.slice(*review_fields))
          changed += 1 if retained != old
          retained
        else
          changed += 1
          source
        end
      end

      (previous_by_id.keys - discovered_by_id.keys).each do |source_id|
        old = previous_by_id.fetch(source_id)
        removed += 1 if old["visibility"] == "public"
        changed += 1 if old["visibility"] != "removed" || old["eligibility"] != "removed"
        merged << old.merge("visibility" => "removed", "eligibility" => "removed").except("screening")
      end

      changed += inherit_owned_repository_rights!(merged, previous_by_id)
      sorted = merged.sort_by { |source| source.fetch("source_id") }
      snapshot_id = EpisodeSourceCatalogSnapshot.id(sorted)
      catalog = {
        "schema_version" => "1.0",
        "snapshot_id" => snapshot_id,
        "refreshed_at" => refreshed_at.utc.iso8601,
        "sources" => sorted
      }
      Result.new(catalog: catalog, added_count: added, removed_count: removed, changed_count: changed)
    end

    private

    def validate_previous_catalog!(catalog)
      schema = JSONSchemer.schema(JSON.parse(File.read(CATALOG_SCHEMA_PATH)))
      raise ArgumentError, "invalid previous catalog" unless schema.validate(catalog).none?

      source_ids = catalog.fetch("sources").map { |source| source.fetch("source_id") }
      raise ArgumentError, "duplicate previous catalog IDs" unless source_ids.uniq.length == source_ids.length
    end

    def site_sources(urls)
      Array(urls).filter_map do |url|
        entry = url.is_a?(Hash) ? url : { "url" => url }
        parsed = URI.parse(entry["url"].to_s)
        next unless parsed.scheme == "https" && parsed.host == SITE_HOST && parsed.userinfo.nil?
        next if parsed.query || parsed.fragment

        source_path = SOURCE_PATHS.find { |pattern, _kind| parsed.path.match?(pattern) }
        next unless source_path

        kind = source_path.last
        canonical_path = if kind == "article"
          parsed.path.delete_suffix("/")
        else
          parsed.path.end_with?("/") ? parsed.path : "#{parsed.path}/"
        end
        canonical_url = "https://#{SITE_HOST}#{canonical_path}"
        candidate(source_id(canonical_url), kind, canonical_url, content_revision: entry["lastmod"])
      rescue URI::InvalidURIError
        nil
      end.uniq { |source| source.fetch("source_id") }
    end

    def github_sources(repositories, authorized_at:)
      Array(repositories).filter_map do |repository|
        next unless repository.is_a?(Hash)

        full_name = repository["full_name"] || repository["repository_full_name"]
        owner_value = repository["owner"]
        owner = (owner_value.is_a?(Hash) ? owner_value["login"] : owner_value) || full_name.to_s.split("/").first
        visibility = repository["visibility"]
        visibility = repository["private"] == false ? "public" : "private" if visibility.nil?
        next unless owner == OWNER && visibility == "public" && repository["private"] != true

        url = repository["html_url"] || repository["display_url"]
        parsed = URI.parse(url.to_s)
        expected_path = full_name.to_s.split("/")
        next unless parsed.scheme == "https" && parsed.host == "github.com" && expected_path.length == 2
        next unless expected_path.first == OWNER && parsed.path == "/#{expected_path.join("/")}"

        authorized = candidate(
          source_id(url), "github_repository", url,
          content_revision: repository.dig("head_commit", "sha") || repository["pushed_at"] || repository["updated_at"],
          index_revision: repository["pushed_at"] || repository["updated_at"],
          topics: repository["topics"],
          locators: repository_locator(repository)
        )
        authorized.merge!(
          "eligibility" => "approved",
          "rights" => "cleared",
          "approved_by" => GITHUB_OWNER_AUTHORIZED_BY,
          "approved_at" => authorized_at.utc.iso8601,
          "approval_policy_ids" => [GITHUB_OWNER_POLICY_ID]
        )
        authorized
      rescue URI::InvalidURIError
        nil
      end.uniq { |source| source.fetch("source_id") }
    end

    def inherit_owned_repository_rights!(sources, previous_by_id)
      changed = 0
      sources.each do |source|
        next unless source["kind"] == "github_file" && source["eligibility"] == "candidate" &&
          source["rights"] == "pending" && source["consent"] == "not_applicable"

        parent = sources.find { |entry| entry["source_id"] == source["parent_source_id"] }
        next unless parent && parent["kind"] == "github_repository" && parent["eligibility"] == "approved" &&
          parent["rights"] == "cleared" && Array(parent["approval_policy_ids"]).include?(GITHUB_OWNER_POLICY_ID)

        source.merge!(
          "eligibility" => "approved",
          "rights" => "cleared",
          "approved_by" => parent["approved_by"],
          "approved_at" => parent["approved_at"],
          "approval_policy_ids" => [GITHUB_OWNER_POLICY_ID]
        )
        previous = previous_by_id[source["source_id"]]
        changed += 1 if previous && previous != source
      end
      changed
    end

    def candidate(id, kind, url, content_revision: nil, index_revision: nil, topics: nil, locators: nil)
      interview = %w[interview public_video].include?(kind)
      source = {
        "source_id" => id,
        "kind" => kind,
        "canonical_url" => url,
        "visibility" => "public",
        "eligibility" => "candidate",
        "rights" => "pending",
        "consent" => interview ? "pending" : "not_applicable"
      }
      source["content_revision"] = content_revision if content_revision.is_a?(String) && !content_revision.empty?
      source["index_revision"] = index_revision if index_revision.is_a?(String) && !index_revision.empty?
      source["topics"] = Array(topics).select { |topic| topic.is_a?(String) && !topic.empty? }.uniq.sort if topics.is_a?(Array) && !topics.empty?
      source["locators"] = locators if locators.is_a?(Array) && !locators.empty?
      source
    end

    def repository_locator(repository)
      commit = repository["head_commit"]
      return [] unless commit.is_a?(Hash)

      sha = commit["sha"]
      url = commit["html_url"]
      return [] unless sha.is_a?(String) && sha.match?(/\A[0-9a-f]{40}\z/) && url == "https://github.com/#{repository["full_name"]}/commit/#{sha}"

      [{ "type" => "repository_commit", "url" => url, "commit" => sha }]
    end

    def source_id(url)
      "source-#{Digest::SHA256.hexdigest(url)}"
    end
  end
end
