# frozen_string_literal: true

require_relative "../../app/services/episode_source_draw_service"

RSpec.describe EpisodeSourceDrawService do
  let(:catalog) do
    {
      "schema_version" => "1.0", "snapshot_id" => "catalog-draw-001", "refreshed_at" => "2026-11-18T12:00:00Z",
      "sources" => [
        approved_source("source-article-001", "article", ["career", "reflection"]),
        approved_source("source-video-001", "public_video", ["career"]),
        approved_source("source-private-001", "article", ["career"], visibility: "private", eligibility: "held"),
        approved_source("source-candidate-001", "article", ["career"], eligibility: "candidate"),
        approved_source("source-uncleared-001", "article", ["career"], rights: "pending", eligibility: "held")
      ]
    }
  end

  it "produces a reproducible draw from explicitly approved public sources" do
    first = described_class.draw(catalog: catalog, seed: "8-ball-01", limit: 1, persist: false)
    second = described_class.draw(catalog: catalog, seed: "8-ball-01", limit: 1, persist: false)

    expect(first.status).to eq("draw_ready")
    expect(first.draw_id).to eq(second.draw_id)
    expect(first.selected_sources.map { |source| source.fetch("source_id") }).to eq(second.selected_sources.map { |source| source.fetch("source_id") })
    expect((first.selected_sources + first.alternates).map { |source| source.fetch("source_id") }.sort)
      .to eq(%w[source-article-001 source-video-001])
  end

  it "applies kind and topic filters and records their canonical form" do
    result = described_class.draw(
      catalog: catalog,
      seed: "topic-draw",
      filters: { "topics" => [" career ", "career"], "kinds" => ["article"] },
      limit: 2,
      persist: false
    )

    expect(result.filters).to eq("kinds" => ["article"], "topics" => ["career"], "exclude_source_ids" => [], "include_source_ids" => [])
    expect(result.selected_sources.map { |source| source.fetch("source_id") }).to eq(["source-article-001"])
  end

  it "returns no candidates rather than relaxing filters or holds" do
    result = described_class.draw(catalog: catalog, seed: "no-match", filters: { "topics" => ["nonexistent"] }, persist: false)

    expect(result.status).to eq("no_eligible_sources")
    expect(result.selected_sources).to be_empty
    expect(result.error_code).to be_nil
  end

  it "excludes explicitly named source IDs and records them in the reproducible filters" do
    result = described_class.draw(
      catalog: catalog, seed: "exclude-one", filters: { "exclude_source_ids" => ["source-article-001"] }, persist: false
    )

    expect(result.filters.fetch("exclude_source_ids")).to eq(["source-article-001"])
    expect((result.selected_sources + result.alternates).map { |source| source.fetch("source_id") }).to eq(["source-video-001"])
  end

  it "draws only explicitly included eligible sources and records the selection boundary" do
    result = described_class.draw(
      catalog: catalog, seed: "include-one", filters: { "include_source_ids" => ["source-article-001"] }, persist: false
    )

    expect(result.filters.fetch("include_source_ids")).to eq(["source-article-001"])
    expect((result.selected_sources + result.alternates).map { |source| source.fetch("source_id") }).to eq(["source-article-001"])
  end

  it "fails closed when an explicitly included source is not eligible" do
    result = described_class.draw(
      catalog: catalog, seed: "include-held", filters: { "include_source_ids" => ["source-private-001"] }, persist: false
    )

    expect(result.status).to eq("held")
    expect(result.error_code).to eq("included_source_not_eligible")
  end

  it "fails closed on duplicate IDs and invalid filters" do
    duplicate = Marshal.load(Marshal.dump(catalog))
    duplicate.fetch("sources") << duplicate.fetch("sources").first
    expect(described_class.draw(catalog: duplicate, seed: "test", persist: false).error_code).to eq("invalid_catalog")
    expect(described_class.draw(catalog: catalog, seed: "test", filters: { "unlisted" => ["x"] }, persist: false).error_code).to eq("invalid_filters")
  end

  it "persists valid draws by default and holds if the private ledger cannot be written" do
    expect(EpisodeSourceDrawLedger).to receive(:append).twice.and_return(true, false)
    expect(described_class.draw(catalog: catalog, seed: "persisted-draw").status).to eq("draw_ready")
    result = described_class.draw(catalog: catalog, seed: "unrecordable-draw")

    expect(result.status).to eq("held")
    expect(result.error_code).to eq("draw_ledger_write_failed")
    expect(result.selected_sources).to be_empty
  end

  def approved_source(id, kind, topics, visibility: "public", eligibility: "approved", rights: "not_applicable")
    source = {
      "source_id" => id,
      "kind" => kind,
      "canonical_url" => "https://www.just3ws.com/#{id}/",
      "visibility" => visibility,
      "eligibility" => eligibility,
      "rights" => rights,
      "consent" => kind == "interview" || kind == "public_video" ? "confirmed" : "not_applicable",
      "topics" => topics
    }
    if eligibility == "approved"
      source.merge!("approved_by" => "reviewer-1", "approved_at" => "2026-11-18T12:00:00Z", "approval_policy_ids" => ["public-source-v1"])
    elsif eligibility == "held"
      source.merge!(
        "reviewed_by" => "local_operator", "reviewed_at" => "2026-11-18T12:00:00Z",
        "review_policy_ids" => ["public-source-review-v1"], "review_hold_code" => "sensitive_context"
      )
    end
    source
  end
end
