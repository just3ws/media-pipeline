# frozen_string_literal: true

require "json"
require "tmpdir"
require_relative "../../app/services/episode_source_draw_ledger"
require_relative "../../app/services/episode_source_draw_service"

RSpec.describe EpisodeSourceDrawLedger do
  around do |example|
    storage_dir = File.dirname(described_class::LEDGER_PATH)
    FileUtils.mkdir_p(storage_dir)
    Dir.mktmpdir("episode-draw-ledger-", storage_dir) do |directory|
      @ledger_path = File.join(directory, "draws.jsonl")
      example.run
    end
  end

  it "persists reproducibility metadata without source text or user questions" do
    catalog = {
      "schema_version" => "1.0", "snapshot_id" => "catalog-ledger-001", "refreshed_at" => "2026-11-18T12:00:00Z",
      "sources" => [
        {
          "source_id" => "source-article-001", "kind" => "article", "canonical_url" => "https://www.just3ws.com/article/",
          "visibility" => "public", "eligibility" => "approved", "rights" => "not_applicable", "consent" => "not_applicable",
          "approved_by" => "reviewer-1", "approved_at" => "2026-11-18T12:00:00Z", "approval_policy_ids" => ["public-v1"]
        }
      ]
    }
    draw = EpisodeSourceDrawService.draw(catalog: catalog, seed: "seed-1", persist: false)

    expect(described_class.append(draw, path: @ledger_path, recorded_at: Time.utc(2026, 11, 18))).to be(true)

    record = JSON.parse(File.read(@ledger_path))
    expect(record.fetch("draw_id")).to eq(draw.draw_id)
    expect(record.fetch("snapshot_id")).to eq(catalog.fetch("snapshot_id"))
    expect(record.fetch("ranked_source_ids")).to eq(["source-article-001"])
    expect(record.keys).not_to include("question", "content", "canonical_url")
    expect(File.stat(@ledger_path).mode.to_s(8)[-3..]).to eq("600")
  end

  it "rejects symlink and out-of-storage ledger paths" do
    outside_path = "/tmp/episode-source-draw-ledger.jsonl"
    draw = Struct.new(:draw_id, :status, :ranked_source_ids, :selected_sources)
      .new("draw-test", "draw_ready", ["source-article-001"], [])
    File.symlink(outside_path, @ledger_path)

    expect(described_class.append(draw, path: @ledger_path)).to be(false)
    expect(described_class.append(draw, path: outside_path)).to be(false)
  end
end
