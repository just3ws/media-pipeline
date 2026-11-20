# frozen_string_literal: true

require "tmpdir"
require "digest"
require_relative "../../app/services/episode_github_file_source_service"

RSpec.describe EpisodeGithubFileSourceService do
  around do |example|
    Dir.mktmpdir("episode-github-file") do |directory|
      @store = EpisodeSourceCatalogStore.new(
        catalog_path: File.join(directory, "catalog.json"),
        lock_path: File.join(directory, "catalog.lock")
      )
      @catalog = approved_repository_catalog
      expect(@store.replace(@catalog, expected_snapshot_id: nil)).to be(true)
      example.run
    end
  end

  it "keeps file rights pending unless the parent has the owned-repository policy" do
    result = service.add(
      repository_source_id: repository_source_id, path: "lib/example.rb",
      start_line: 12, end_line: 24, expected_snapshot_id: @catalog.fetch("snapshot_id")
    )
    saved = @store.read
    source = saved.fetch("sources").find { |entry| entry["source_id"] == result.source_id }
    locator_url = "https://github.com/just3ws/example/blob/#{SERVICE_GITHUB_COMMIT}/lib/example.rb#L12-L24"

    expect(result).to have_attributes(status: "created", source_id: "source-#{Digest::SHA256.hexdigest(locator_url)}")
    expect(source).to include(
      "kind" => "github_file", "parent_source_id" => repository_source_id,
      "canonical_url" => locator_url, "content_revision" => SERVICE_GITHUB_COMMIT,
      "visibility" => "public", "eligibility" => "candidate", "rights" => "pending", "consent" => "not_applicable"
    )
    expect(source.fetch("locators").first).to include(
      "type" => "commit_file_lines", "commit" => SERVICE_GITHUB_COMMIT, "path" => "lib/example.rb",
      "start_line" => 12, "end_line" => 24, "url" => locator_url
    )
    expect(saved.fetch("snapshot_id")).not_to eq(@catalog.fetch("snapshot_id"))
  end

  it "inherits rights approval for a file only from the owned-repository policy" do
    parent = @catalog.fetch("sources").first
    parent.merge!(
      "approved_by" => EpisodeSourceCatalogBuilder::GITHUB_OWNER_AUTHORIZED_BY,
      "approval_policy_ids" => [EpisodeSourceCatalogBuilder::GITHUB_OWNER_POLICY_ID]
    )
    old_snapshot_id = @store.read.fetch("snapshot_id")
    @catalog["snapshot_id"] = EpisodeSourceCatalogSnapshot.id(@catalog.fetch("sources"))
    expect(@store.replace(@catalog, expected_snapshot_id: old_snapshot_id)).to be(true)

    result = service.add(
      repository_source_id: repository_source_id, path: "lib/example.rb",
      start_line: 12, end_line: 24, expected_snapshot_id: @catalog.fetch("snapshot_id")
    )
    source = @store.read.fetch("sources").find { |entry| entry["source_id"] == result.source_id }

    expect(source).to include(
      "eligibility" => "approved", "rights" => "cleared",
      "approved_by" => EpisodeSourceCatalogBuilder::GITHUB_OWNER_AUTHORIZED_BY,
      "approval_policy_ids" => [EpisodeSourceCatalogBuilder::GITHUB_OWNER_POLICY_ID]
    )
  end

  it "returns the same source identity for a repeated locator without duplicating it" do
    args = {
      repository_source_id: repository_source_id, path: "README.md", start_line: 1, end_line: 5,
      expected_snapshot_id: @catalog.fetch("snapshot_id")
    }
    first = service.add(**args)
    second = service.add(**args.merge(expected_snapshot_id: first.snapshot_id))

    expect(first.status).to eq("created")
    expect(second.status).to eq("already_exists")
    expect(@store.read.fetch("sources").count { |source| source["kind"] == "github_file" }).to eq(1)
  end

  it "requires the current snapshot and an approved public repository" do
    stale = service.add(
      repository_source_id: repository_source_id, path: "lib/example.rb", start_line: 1, end_line: 2,
      expected_snapshot_id: "catalog-000000000000000000000000"
    )
    expect(stale.error_code).to eq("stale_catalog_snapshot")

    changed = @catalog.deep_dup
    changed.fetch("sources").first["eligibility"] = "candidate"
    changed["snapshot_id"] = EpisodeSourceCatalogSnapshot.id(changed.fetch("sources"))
    expect(@store.replace(changed, expected_snapshot_id: @catalog.fetch("snapshot_id"))).to be(true)
    rejected = service.add(
      repository_source_id: repository_source_id, path: "lib/example.rb", start_line: 1, end_line: 2,
      expected_snapshot_id: changed.fetch("snapshot_id")
    )
    expect(rejected.error_code).to eq("repository_not_eligible")
  end

  it "rejects unsafe paths and excessive or invalid line ranges without writing" do
    [
      { path: "../secret.rb", start_line: 1, end_line: 2 },
      { path: "/absolute.rb", start_line: 1, end_line: 2 },
      { path: "lib/a.rb", start_line: 0, end_line: 2 },
      { path: "lib/a.rb", start_line: 3, end_line: 2 },
      { path: "lib/a.rb", start_line: 1, end_line: 301 }
    ].each do |input|
      result = service.add(
        repository_source_id: repository_source_id, expected_snapshot_id: @catalog.fetch("snapshot_id"), **input
      )
      expect(result.error_code).to eq("invalid_code_locator")
    end
    expect(@store.read.fetch("sources").length).to eq(1)
  end

  it "preserves file candidates through public repository refresh and removes them when the repo disappears" do
    created = service.add(
      repository_source_id: repository_source_id, path: "lib/example.rb", start_line: 2, end_line: 4,
      expected_snapshot_id: @catalog.fetch("snapshot_id")
    )
    file_source = @store.read.fetch("sources").find { |entry| entry["source_id"] == created.source_id }
    repository = repository_entry
    refreshed = EpisodeSourceCatalogBuilder.build(
      sitemap_urls: [], repositories: [repository], previous_catalog: @store.read
    )
    retained = refreshed.catalog.fetch("sources").find { |entry| entry["source_id"] == created.source_id }
    expect(retained).to eq(file_source)

    removed = EpisodeSourceCatalogBuilder.build(
      sitemap_urls: [], repositories: [], previous_catalog: refreshed.catalog
    ).catalog.fetch("sources").find { |entry| entry["source_id"] == created.source_id }
    expect(removed.slice("visibility", "eligibility")).to eq("visibility" => "removed", "eligibility" => "removed")
  end

  private

  SERVICE_GITHUB_COMMIT = "a" * 40

  def service
    described_class.new(store: @store, clock: -> { Time.utc(2026, 11, 18, 12) })
  end

  def repository_entry
    {
      "full_name" => "just3ws/example", "html_url" => "https://github.com/just3ws/example",
      "visibility" => "public", "private" => false, "pushed_at" => "2026-11-18T10:00:00Z",
      "head_commit" => { "sha" => SERVICE_GITHUB_COMMIT, "html_url" => "https://github.com/just3ws/example/commit/#{SERVICE_GITHUB_COMMIT}" }
    }
  end

  def approved_repository_catalog
    source_id = repository_source_id
    repository = {
      "source_id" => source_id, "kind" => "github_repository",
      "canonical_url" => "https://github.com/just3ws/example", "content_revision" => SERVICE_GITHUB_COMMIT,
      "index_revision" => "2026-11-18T10:00:00Z", "visibility" => "public", "eligibility" => "approved",
      "rights" => "cleared", "consent" => "not_applicable", "approved_by" => "local_operator",
      "approved_at" => "2026-11-18T12:00:00Z", "approval_policy_ids" => ["public-source-review-v1"],
      "locators" => [{ "type" => "repository_commit", "url" => "https://github.com/just3ws/example/commit/#{SERVICE_GITHUB_COMMIT}", "commit" => SERVICE_GITHUB_COMMIT }]
    }
    catalog = {
      "schema_version" => "1.0", "snapshot_id" => "catalog-github-file-0000000000000000",
      "refreshed_at" => "2026-11-18T12:00:00Z", "sources" => [repository]
    }
    catalog["snapshot_id"] = EpisodeSourceCatalogSnapshot.id(catalog.fetch("sources"))
    catalog
  end

  def repository_source_id
    "source-#{Digest::SHA256.hexdigest("https://github.com/just3ws/example")}"
  end
end
