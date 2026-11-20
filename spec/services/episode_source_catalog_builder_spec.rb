# frozen_string_literal: true

require "json_schemer"
require_relative "../../app/services/episode_source_catalog_builder"

RSpec.describe EpisodeSourceCatalogBuilder do
  let(:sitemap_urls) do
    [
      { "url" => "https://www.just3ws.com/interviews/interview-one/", "lastmod" => "2026-11-17T10:00:00Z" },
      { "url" => "https://www.just3ws.com/videos/video-one", "lastmod" => "2026-11-17T10:00:00Z" },
      { "url" => "https://www.just3ws.com/2020/01/02/public-article.html/", "lastmod" => "2026-11-17T10:00:00Z" },
      "https://www.just3ws.com/interviews/",
      "https://www.just3ws.com/resume/",
      "https://just3ws.localhost/interviews/local-only/",
      "https://www.just3ws.com/interviews/private-candidate/?preview=1"
    ]
  end
  let(:repositories) do
    [
      { "full_name" => "just3ws/public-code", "html_url" => "https://github.com/just3ws/public-code", "visibility" => "public", "private" => false, "pushed_at" => "2026-11-17T10:00:00Z", "topics" => ["ruby", "media"], "head_commit" => { "sha" => "a" * 40, "html_url" => "https://github.com/just3ws/public-code/commit/#{"a" * 40}" } },
      { "full_name" => "just3ws/archived-code", "html_url" => "https://github.com/just3ws/archived-code", "visibility" => "public", "private" => false, "archived" => true, "pushed_at" => "2026-11-17T10:00:00Z" },
      { "full_name" => "just3ws/private-code", "html_url" => "https://github.com/just3ws/private-code", "visibility" => "private", "private" => true },
      { "full_name" => "elsewhere/public-code", "html_url" => "https://github.com/elsewhere/public-code", "visibility" => "public", "private" => false }
    ]
  end

  it "approves rights only for public repositories owned by the configured account" do
    result = described_class.build(sitemap_urls: sitemap_urls, repositories: repositories)
    sources = result.catalog.fetch("sources")
    schema = JSONSchemer.schema(JSON.parse(File.read(EpisodeSourceCatalogBuilder::CATALOG_SCHEMA_PATH)))

    expect(sources.size).to eq(5)
    expect(sources.select { |source| source.fetch("kind") != "github_repository" }
      .map { |source| source.fetch("eligibility") }.uniq).to eq(["candidate"])
    expect(sources.find { |source| source.fetch("kind") == "article" }.fetch("canonical_url"))
      .to eq("https://www.just3ws.com/2020/01/02/public-article.html")
    expect(sources.find { |source| source.fetch("kind") == "public_video" }.fetch("canonical_url"))
      .to eq("https://www.just3ws.com/videos/video-one/")
    expect(sources.map { |source| source.fetch("canonical_url") }).not_to include("https://www.just3ws.com/resume/")
    expect(sources.any? { |source| source.fetch("canonical_url").include?("private-code") }).to be(false)
    expect(sources.find { |source| source.fetch("kind") == "interview" }.fetch("consent")).to eq("pending")
    expect(sources.reject { |source| source.fetch("kind") == "github_repository" }
      .all? { |source| source.fetch("rights") == "pending" && !source.key?("screening") }).to be(true)
    repository_source = sources.find { |source| source.fetch("canonical_url").end_with?("/public-code") }
    expect(repository_source).to include(
      "eligibility" => "approved", "rights" => "cleared",
      "approved_by" => described_class::GITHUB_OWNER_AUTHORIZED_BY,
      "approval_policy_ids" => [described_class::GITHUB_OWNER_POLICY_ID]
    )
    expect(sources.count { |source| source["kind"] == "github_repository" && source["eligibility"] == "approved" }).to eq(2)
    expect(repository_source.fetch("topics")).to eq(["media", "ruby"])
    expect(repository_source.fetch("content_revision")).to eq("a" * 40)
    expect(repository_source.fetch("locators")).to eq([
      { "type" => "repository_commit", "url" => "https://github.com/just3ws/public-code/commit/#{"a" * 40}", "commit" => "a" * 40 }
    ])
    expect(schema.validate(result.catalog).to_a).to be_empty
  end

  it "uses stable IDs and preserves human review only while the exact public source remains listed" do
    first = described_class.build(sitemap_urls: sitemap_urls, repositories: repositories)
    reviewed = JSON.parse(JSON.generate(first.catalog))
    article = reviewed.fetch("sources").find { |source| source.fetch("kind") == "article" }
    article.merge!(
      "eligibility" => "approved", "rights" => "cleared", "screening" => "clear",
      "approved_by" => "reviewer-1", "approved_at" => "2026-11-18T12:00:00Z",
      "approval_policy_ids" => ["public-series-v1"]
    )
    removed_url = "https://www.just3ws.com/videos/video-one/"
    second_urls = sitemap_urls.reject do |entry|
      url = entry.is_a?(Hash) ? entry.fetch("url") : entry
      url.include?("video-one")
    end
    second = described_class.build(
      sitemap_urls: second_urls,
      repositories: repositories,
      previous_catalog: reviewed,
      refreshed_at: Time.utc(2026, 11, 19)
    )
    retained_article = second.catalog.fetch("sources").find { |source| source.fetch("source_id") == article.fetch("source_id") }
    removed_video = second.catalog.fetch("sources").find { |source| source.fetch("canonical_url") == removed_url }

    expect(retained_article.fetch("eligibility")).to eq("approved")
    expect(second.removed_count).to eq(1)
    expect(removed_video.slice("visibility", "eligibility")).to eq(
      "visibility" => "removed", "eligibility" => "removed"
    )
    expect(removed_video).not_to have_key("screening")
    expect(second.catalog.fetch("sources").map { |source| source.fetch("source_id") }.uniq.length)
      .to eq(second.catalog.fetch("sources").length)
  end

  it "resets prior review when the public source revision changes" do
    first = described_class.build(sitemap_urls: sitemap_urls, repositories: repositories)
    reviewed = JSON.parse(JSON.generate(first.catalog))
    article = reviewed.fetch("sources").find { |source| source.fetch("kind") == "article" }
    article.merge!(
      "eligibility" => "approved", "rights" => "cleared", "screening" => "clear",
      "approved_by" => "reviewer-1", "approved_at" => "2026-11-18T12:00:00Z",
      "approval_policy_ids" => ["public-series-v1"]
    )
    updated_urls = sitemap_urls.map do |entry|
      entry.is_a?(Hash) && entry.fetch("url").include?("public-article") ? entry.merge("lastmod" => "2026-11-18T10:00:00Z") : entry
    end

    refreshed = described_class.build(sitemap_urls: updated_urls, repositories: repositories, previous_catalog: reviewed)
    updated_article = refreshed.catalog.fetch("sources").find { |source| source.fetch("source_id") == article.fetch("source_id") }

    expect(updated_article.fetch("eligibility")).to eq("candidate")
    expect(updated_article.fetch("rights")).to eq("pending")
    expect(updated_article).not_to have_key("screening")
    expect(updated_article).not_to have_key("approved_by")
  end

  it "pins GitHub repository records to immutable commits while retaining the owner's rights authorization" do
    first = described_class.build(sitemap_urls: sitemap_urls, repositories: repositories)
    reviewed = JSON.parse(JSON.generate(first.catalog))
    repository = reviewed.fetch("sources").find { |source| source.fetch("canonical_url").end_with?("/public-code") }
    repository.merge!(
      "eligibility" => "approved", "rights" => "cleared", "consent" => "not_applicable",
      "approved_by" => "reviewer-1", "approved_at" => "2026-11-18T12:00:00Z",
      "approval_policy_ids" => ["public-series-v1"]
    )
    sha = "b" * 40
    changed_repositories = repositories.map do |entry|
      entry["full_name"] == "just3ws/public-code" ? entry.merge(
        "pushed_at" => "2026-11-18T10:00:00Z",
        "head_commit" => { "sha" => sha, "html_url" => "https://github.com/just3ws/public-code/commit/#{sha}" }
      ) : entry
    end

    refreshed = described_class.build(sitemap_urls: sitemap_urls, repositories: changed_repositories, previous_catalog: reviewed)
    changed_source = refreshed.catalog.fetch("sources").find { |source| source.fetch("canonical_url") == repository.fetch("canonical_url") }

    expect(changed_source.fetch("eligibility")).to eq("approved")
    expect(changed_source.fetch("rights")).to eq("cleared")
    expect(changed_source.fetch("approval_policy_ids")).to eq([described_class::GITHUB_OWNER_POLICY_ID])
    expect(changed_source.fetch("content_revision")).to eq(sha)
    expect(changed_source.fetch("locators").first.fetch("commit")).to eq(sha)
    expect(changed_source.fetch("approved_by")).to eq(described_class::GITHUB_OWNER_AUTHORIZED_BY)
  end

  it "preserves revision-pinned file candidates while their public repository remains cataloged" do
    initial = described_class.build(sitemap_urls: sitemap_urls, repositories: repositories)
    catalog = JSON.parse(JSON.generate(initial.catalog))
    repository = catalog.fetch("sources").find { |source| source["canonical_url"].end_with?("/public-code") }
    commit = repository.fetch("content_revision")
    file_url = "#{repository.fetch("canonical_url")}/blob/#{commit}/lib/example.rb#L3-L8"
    file_source = {
      "source_id" => "source-#{Digest::SHA256.hexdigest(file_url)}", "parent_source_id" => repository.fetch("source_id"),
      "kind" => "github_file", "canonical_url" => file_url, "content_revision" => commit,
      "visibility" => "public", "eligibility" => "approved", "rights" => "cleared", "consent" => "not_applicable",
      "approved_by" => "local_operator", "approved_at" => "2026-11-18T12:00:00Z",
      "approval_policy_ids" => ["public-source-review-v1"],
      "locators" => [{ "type" => "commit_file_lines", "url" => file_url, "commit" => commit,
        "path" => "lib/example.rb", "start_line" => 3, "end_line" => 8 }]
    }
    catalog.fetch("sources") << file_source
    catalog["snapshot_id"] = EpisodeSourceCatalogSnapshot.id(catalog.fetch("sources"))
    schema = JSONSchemer.schema(JSON.parse(File.read(EpisodeSourceCatalogBuilder::CATALOG_SCHEMA_PATH)))
    expect(schema.validate(catalog).to_a).to be_empty

    refreshed = described_class.build(
      sitemap_urls: sitemap_urls, repositories: repositories, previous_catalog: catalog
    )
    expect(refreshed.catalog.fetch("sources").find { |source| source["source_id"] == file_source["source_id"] })
      .to eq(file_source)

    removed = described_class.build(sitemap_urls: sitemap_urls, repositories: [], previous_catalog: refreshed.catalog)
    removed_file = removed.catalog.fetch("sources").find { |source| source["source_id"] == file_source["source_id"] }
    expect(removed_file.slice("visibility", "eligibility")).to eq("visibility" => "removed", "eligibility" => "removed")
  end

  it "rejects a malformed previous catalog instead of carrying its decisions forward" do
    expect do
      described_class.build(sitemap_urls: sitemap_urls, repositories: repositories, previous_catalog: { "sources" => [] })
    end.to raise_error(ArgumentError, "invalid previous catalog")
  end

  it "changes corpus snapshot identity when a source review decision changes" do
    catalog = described_class.build(sitemap_urls: sitemap_urls, repositories: repositories).catalog
    changed = JSON.parse(JSON.generate(catalog))
    source = changed.fetch("sources").find { |entry| entry.fetch("kind") == "article" }
    source.merge!(
      "eligibility" => "approved", "rights" => "cleared", "consent" => "not_applicable",
      "approved_by" => "reviewer-1", "approved_at" => "2026-11-18T12:00:00Z",
      "approval_policy_ids" => ["public-source-v1"]
    )

    expect(EpisodeSourceCatalogSnapshot.id(catalog.fetch("sources"))).not_to eq(
      EpisodeSourceCatalogSnapshot.id(changed.fetch("sources"))
    )
  end
end
