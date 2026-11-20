# frozen_string_literal: true

require "digest"
require "json"
require "json_schemer"
require_relative "episode_package_contract"
require_relative "episode_source_draw_ledger"

class EpisodeSourceDrawService
  SOURCE_KINDS = %w[interview article public_video github_repository github_file github_issue github_pull_request github_release].freeze
  MAX_SEED_BYTES = 128
  MAX_SELECTION = 12

  Result = Data.define(:status, :draw_id, :snapshot_id, :seed, :filters, :limit, :ranked_source_ids, :selected_sources, :alternates, :error_code) do
    def selected? = !selected_sources.empty?
  end

  class << self
    def draw(catalog:, seed:, filters: {}, limit: 1, persist: true)
      return empty("invalid_catalog") unless valid_catalog?(catalog)
      return empty("invalid_seed", snapshot_id: catalog["snapshot_id"]) unless valid_seed?(seed)
      return empty("invalid_filters", snapshot_id: catalog["snapshot_id"]) unless normalized_filters(filters)
      return empty("invalid_limit", snapshot_id: catalog["snapshot_id"]) unless limit.is_a?(Integer) && limit.between?(1, MAX_SELECTION)

      canonical_filters = normalized_filters(filters)
      approved = catalog.fetch("sources").select { |source| eligible?(source, canonical_filters) }
      included_ids = canonical_filters.fetch("include_source_ids")
      return empty("included_source_not_eligible", snapshot_id: catalog.fetch("snapshot_id")) if
        (included_ids - approved.map { |source| source.fetch("source_id") }).any?

      eligible = included_ids.empty? ? approved : approved.select { |source| included_ids.include?(source.fetch("source_id")) }
      ranked = eligible.sort_by { |source| Digest::SHA256.hexdigest("#{seed}\0#{source.fetch("source_id")}") }
      selected = ranked.first(limit)
      alternates = ranked.drop(limit)
      draw_payload = {
        "snapshot_id" => catalog.fetch("snapshot_id"), "seed" => seed,
        "filters" => canonical_filters, "limit" => limit,
        "selected_source_ids" => selected.map { |source| source.fetch("source_id") }
      }
      result = Result.new(
        status: selected.empty? ? "no_eligible_sources" : "draw_ready",
        draw_id: "draw-#{Digest::SHA256.hexdigest(JSON.generate(draw_payload))[0, 24]}",
        snapshot_id: catalog.fetch("snapshot_id"), seed: seed,
        filters: canonical_filters.freeze, limit: limit,
        ranked_source_ids: ranked.map { |source| source.fetch("source_id") }.freeze,
        selected_sources: selected.freeze,
        alternates: alternates.freeze, error_code: nil
      )
      return result unless persist

      EpisodeSourceDrawLedger.append(result) ? result : empty("draw_ledger_write_failed", snapshot_id: catalog.fetch("snapshot_id"))
    end

    private

    def valid_catalog?(catalog)
      catalog.is_a?(Hash) && catalog_schemer.validate(catalog).none? &&
        catalog.fetch("sources").map { |source| source.fetch("source_id") }.uniq.length == catalog.fetch("sources").length
    rescue JSON::ParserError, SystemCallError, KeyError
      false
    end

    def valid_seed?(seed)
      seed.is_a?(String) && !seed.strip.empty? && seed.bytesize <= MAX_SEED_BYTES
    end

    def normalized_filters(filters)
      return nil unless filters.is_a?(Hash) && (filters.keys - %w[kinds topics exclude_source_ids include_source_ids]).empty?

      kinds = Array(filters.fetch("kinds", []))
      topics = Array(filters.fetch("topics", []))
      excluded_ids = Array(filters.fetch("exclude_source_ids", []))
      included_ids = Array(filters.fetch("include_source_ids", []))
      return nil unless kinds.all? { |kind| kind.is_a?(String) && SOURCE_KINDS.include?(kind) }
      return nil unless topics.all? { |topic| topic.is_a?(String) && !topic.strip.empty? && topic.bytesize <= 120 }
      return nil unless excluded_ids.length <= 100 && excluded_ids.all? { |id| id.is_a?(String) && id.match?(/\A[A-Za-z0-9][A-Za-z0-9._:-]{2,127}\z/) }
      return nil unless included_ids.length <= MAX_SELECTION && included_ids.all? { |id| id.is_a?(String) && id.match?(/\A[A-Za-z0-9][A-Za-z0-9._:-]{2,127}\z/) }
      return nil unless (excluded_ids & included_ids).empty?

      { "kinds" => kinds.uniq.sort, "topics" => topics.map(&:strip).uniq.sort,
        "exclude_source_ids" => excluded_ids.uniq.sort, "include_source_ids" => included_ids.uniq.sort }
    end

    def eligible?(source, filters)
      return false unless source["visibility"] == "public" && source["eligibility"] == "approved"
      return false unless %w[cleared not_applicable].include?(source["rights"])
      return false unless %w[confirmed not_applicable].include?(source["consent"])
      return false if source["kind"] == "interview" && source["consent"] != "confirmed"
      return false if filters["exclude_source_ids"].include?(source["source_id"])
      return false if filters["kinds"].any? && !filters["kinds"].include?(source["kind"])
      return false if filters["topics"].any? && (Array(source["topics"]) & filters["topics"]).empty?

      true
    end

    def catalog_schemer
      @catalog_schemer ||= JSONSchemer.schema(JSON.parse(File.read(EpisodePackageContract::SOURCE_CATALOG_SCHEMA_PATH)))
    end

    def empty(error_code, snapshot_id: nil)
      Result.new(status: "held", draw_id: nil, snapshot_id: snapshot_id, seed: nil, filters: {}.freeze,
        limit: nil, ranked_source_ids: [].freeze, selected_sources: [].freeze, alternates: [].freeze, error_code: error_code)
    end
  end
end
