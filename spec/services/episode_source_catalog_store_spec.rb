# frozen_string_literal: true

require "tmpdir"
require_relative "../../app/services/episode_source_catalog_store"

RSpec.describe EpisodeSourceCatalogStore do
  around do |example|
    Dir.mktmpdir("episode-catalog-store") do |directory|
      @catalog_path = File.join(directory, "catalog.json")
      @store = described_class.new(catalog_path: @catalog_path, lock_path: File.join(directory, "catalog.lock"))
      example.run
    end
  end

  it "atomically stores validated catalogs with private permissions and rejects stale replacement" do
    catalog = {
      "schema_version" => "1.0", "snapshot_id" => "catalog-store-001", "refreshed_at" => "2026-11-18T12:00:00Z",
      "sources" => [{
        "source_id" => "source-article-001", "kind" => "article", "canonical_url" => "https://www.just3ws.com/article/",
        "visibility" => "public", "eligibility" => "candidate", "rights" => "pending", "consent" => "not_applicable"
      }]
    }

    expect(@store.replace(catalog, expected_snapshot_id: nil)).to be(true)
    expect(@store.read).to eq(catalog)
    expect(File.stat(@catalog_path).mode.to_s(8)[-3..]).to eq("600")
    expect(@store.replace(catalog, expected_snapshot_id: "stale-snapshot")).to be(false)
  end

  it "rejects invalid or duplicate source catalogs" do
    invalid = { "schema_version" => "1.0", "snapshot_id" => "bad", "sources" => [] }
    expect { @store.replace(invalid, expected_snapshot_id: nil) }.to raise_error("catalog_invalid")
    expect(@store.read).to be_nil
  end
end
