# frozen_string_literal: true

require "tmpdir"
require "digest"
require_relative "../../app/services/episode_source_review_service"
require_relative "../../app/services/episode_source_catalog_builder"

RSpec.describe EpisodeSourceReviewService do
  around do |example|
    Dir.mktmpdir("episode-source-review") do |directory|
      @store = EpisodeSourceCatalogStore.new(
        catalog_path: File.join(directory, "catalog.json"),
        lock_path: File.join(directory, "catalog.lock")
      )
      @catalog = candidate_catalog
      expect(@store.replace(@catalog, expected_snapshot_id: nil)).to be(true)
      example.run
    end
  end

  it "approves only after public visibility, rights, and consent decisions and changes snapshot identity" do
    old_snapshot = @catalog.fetch("snapshot_id")

    result = described_class.review(
      source_id: source_id, expected_snapshot_id: old_snapshot,
      decision: "approve", visibility: "public", rights: "cleared", consent: "not_applicable",
      reviewed_at: Time.utc(2026, 11, 18), store: @store
    )
    saved = @store.read
    source = saved.fetch("sources").first

    expect(result.status).to eq("saved")
    expect(result.snapshot_id).not_to eq(old_snapshot)
    expect(source.slice("eligibility", "approved_by", "reviewed_by")).to eq(
      "eligibility" => "approved", "approved_by" => "local_operator", "reviewed_by" => "local_operator"
    )
  end

  it "does not approve an interview without confirmed consent" do
    catalog = candidate_catalog(kind: "interview", consent: "pending")
    expect(@store.replace(catalog, expected_snapshot_id: @catalog.fetch("snapshot_id"))).to be(true)

    result = described_class.review(
      source_id: source_id, expected_snapshot_id: catalog.fetch("snapshot_id"),
      decision: "approve", visibility: "public", rights: "cleared", consent: "pending", store: @store
    )

    expect(result.error_code).to eq("source_review_requirements_unmet")
    expect(@store.read.fetch("sources").first.fetch("eligibility")).to eq("candidate")
  end

  it "records a structured hold and preserves it across source-index refreshes" do
    held = described_class.review(
      source_id: source_id, expected_snapshot_id: @catalog.fetch("snapshot_id"),
      decision: "hold", visibility: "private", rights: "pending", consent: "not_applicable",
      hold_code: "content_not_public", store: @store
    )

    expect(held.status).to eq("saved")
    saved_source = @store.read.fetch("sources").first
    expect(saved_source.slice("visibility", "eligibility", "review_hold_code")).to eq(
      "visibility" => "private", "eligibility" => "held", "review_hold_code" => "content_not_public"
    )
    refreshed = EpisodeSourceCatalogBuilder.build(
      sitemap_urls: [{ "url" => "https://www.just3ws.com/2020/01/02/example", "lastmod" => "2026-11-18T12:00:00Z" }],
      repositories: [], previous_catalog: @store.read
    )
    expect(refreshed.catalog.fetch("sources").first.slice("visibility", "eligibility")).to eq(
      "visibility" => "private", "eligibility" => "held"
    )
  end

  it "rejects stale snapshots and invalid decision states" do
    stale = described_class.review(
      source_id: source_id, expected_snapshot_id: "catalog-old",
      decision: "approve", visibility: "public", rights: "cleared", consent: "not_applicable", store: @store
    )
    invalid = described_class.review(
      source_id: source_id, expected_snapshot_id: @catalog.fetch("snapshot_id"),
      decision: "approve", visibility: "public", rights: "pending", consent: "not_applicable", store: @store
    )

    expect(stale.error_code).to eq("stale_catalog_snapshot")
    expect(invalid.error_code).to eq("source_review_requirements_unmet")
    expect(@store.read.fetch("sources").first.fetch("eligibility")).to eq("candidate")
  end

  private

  def candidate_catalog(kind: "article", consent: "not_applicable")
    source = {
      "source_id" => source_id, "kind" => kind,
      "canonical_url" => "https://www.just3ws.com/2020/01/02/example",
      "visibility" => "public", "eligibility" => "candidate", "rights" => "pending", "consent" => consent
    }
    {
      "schema_version" => "1.0", "snapshot_id" => "catalog-source-review-001",
      "refreshed_at" => "2026-11-18T12:00:00Z", "sources" => [source]
    }
  end

  def source_id
    "source-#{Digest::SHA256.hexdigest("https://www.just3ws.com/2020/01/02/example")}"
  end
end
