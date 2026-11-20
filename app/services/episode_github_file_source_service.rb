# frozen_string_literal: true

require "digest"
require "json"
require "uri"
require_relative "episode_source_catalog_builder"
require_relative "episode_source_catalog_snapshot"
require_relative "episode_source_catalog_store"

class EpisodeGithubFileSourceService
  MAX_PATH_BYTES = 1_024
  MAX_LINE_RANGE = 300
  COMMIT_SHA = /\A[0-9a-f]{40}\z/
  OWNED_REPOSITORY_POLICY_ID = EpisodeSourceCatalogBuilder::GITHUB_OWNER_POLICY_ID

  Result = Data.define(:status, :source_id, :snapshot_id, :error_code) do
    def created? = status == "created"
    def available? = %w[created already_exists].include?(status)
  end

  def initialize(store: EpisodeSourceCatalogStore, clock: -> { Time.now.utc })
    @store = store
    @clock = clock
  end

  def add(repository_source_id:, path:, start_line:, end_line:, expected_snapshot_id:)
    return result("held", error_code: "invalid_code_locator") unless valid_input?(repository_source_id, path, start_line, end_line, expected_snapshot_id)

    @store.update do |catalog|
      next [nil, result("held", error_code: "source_catalog_unavailable")] unless catalog
      next [nil, result("held", snapshot_id: catalog["snapshot_id"], error_code: "stale_catalog_snapshot")] unless catalog["snapshot_id"] == expected_snapshot_id

      repository = catalog.fetch("sources").find { |source| source["source_id"] == repository_source_id }
      next [nil, result("held", error_code: "repository_not_eligible")] unless eligible_repository?(repository)

      commit = repository.fetch("content_revision")
      canonical_url = canonical_file_url(repository, commit, path, start_line, end_line)
      source_id = "source-#{Digest::SHA256.hexdigest(canonical_url)}"
      existing = catalog.fetch("sources").find { |source| source["source_id"] == source_id }
      if existing
        next [nil, result("already_exists", source_id: source_id, snapshot_id: catalog.fetch("snapshot_id"))]
      end

      code_source = {
        "source_id" => source_id,
        "parent_source_id" => repository_source_id,
        "kind" => "github_file",
        "canonical_url" => canonical_url,
        "content_revision" => commit,
        "index_revision" => repository["index_revision"],
        "visibility" => "public",
        "eligibility" => owned_repository_authorized?(repository) ? "approved" : "candidate",
        "rights" => owned_repository_authorized?(repository) ? "cleared" : "pending",
        "consent" => "not_applicable",
        "locators" => [{
          "type" => "commit_file_lines",
          "url" => canonical_url,
          "commit" => commit,
          "path" => path,
          "start_line" => start_line,
          "end_line" => end_line
        }]
      }.compact
      if owned_repository_authorized?(repository)
        code_source.merge!(
          "approved_by" => repository.fetch("approved_by"),
          "approved_at" => repository.fetch("approved_at"),
          "approval_policy_ids" => [OWNED_REPOSITORY_POLICY_ID]
        )
      end
      updated = JSON.parse(JSON.generate(catalog))
      updated.fetch("sources") << code_source
      updated["sources"].sort_by! { |source| source.fetch("source_id") }
      updated["snapshot_id"] = EpisodeSourceCatalogSnapshot.id(updated.fetch("sources"))
      [updated, result("created", source_id: source_id, snapshot_id: updated.fetch("snapshot_id"))]
    end
  rescue StandardError
    result("held", error_code: "github_file_source_persistence_failed")
  end

  private

  def valid_input?(repository_source_id, path, start_line, end_line, snapshot_id)
    repository_source_id.is_a?(String) && repository_source_id.match?(/\Asource-[a-f0-9]{64}\z/) &&
      valid_path?(path) && start_line.is_a?(Integer) && end_line.is_a?(Integer) &&
      start_line.positive? && end_line >= start_line && end_line - start_line + 1 <= MAX_LINE_RANGE &&
      snapshot_id.is_a?(String) && snapshot_id.match?(/\Acatalog-[a-f0-9]{24}\z/)
  end

  def valid_path?(path)
    return false unless path.is_a?(String) && path.bytesize.between?(1, MAX_PATH_BYTES)
    return false if path.match?(/[\x00-\x1f\x7f\\?#]/)

    segments = path.split("/", -1)
    segments.none?(&:empty?) && segments.none? { |segment| [".", ".."].include?(segment) }
  end

  def eligible_repository?(source)
    source.is_a?(Hash) && source["kind"] == "github_repository" &&
      source["visibility"] == "public" && source["eligibility"] == "approved" &&
      %w[cleared not_applicable].include?(source["rights"]) && source["consent"] == "not_applicable" &&
      source["canonical_url"].to_s.match?(%r{\Ahttps://github\.com/just3ws/[A-Za-z0-9_.-]+\z}) &&
      source["source_id"] == "source-#{Digest::SHA256.hexdigest(source["canonical_url"])}" &&
      source["content_revision"].to_s.match?(COMMIT_SHA) &&
      Array(source["locators"]).any? do |locator|
        locator["type"] == "repository_commit" && locator["commit"] == source["content_revision"] &&
          locator["url"] == "#{source["canonical_url"]}/commit/#{source["content_revision"]}"
      end
  end

  def owned_repository_authorized?(source)
    Array(source["approval_policy_ids"]).include?(OWNED_REPOSITORY_POLICY_ID) &&
      source["approved_by"].is_a?(String) && source["approved_at"].is_a?(String)
  end

  def canonical_file_url(repository, commit, path, start_line, end_line)
    encoded_path = URI::DEFAULT_PARSER.escape(path, /[^A-Za-z0-9._~\/-]/)
    "#{repository.fetch("canonical_url")}/blob/#{commit}/#{encoded_path}#L#{start_line}-L#{end_line}"
  end

  def result(status, source_id: nil, snapshot_id: nil, error_code: nil)
    Result.new(status: status, source_id: source_id, snapshot_id: snapshot_id, error_code: error_code)
  end
end
