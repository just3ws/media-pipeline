# frozen_string_literal: true

require "rails_helper"

RSpec.describe PanoramicCatalogService do
  subject(:catalog) { described_class.load }

  it "loads the versioned inventory with unique IDs, responsibility slots, sources, and typed relations" do
    ids = (catalog.catalog.fetch("communities") + catalog.catalog.fetch("domains") + catalog.catalog.fetch("assets")).map { |item| item.fetch("id") }

    expect(catalog.catalog.fetch("schema_version")).to eq(1)
    expect(ids).to eq(ids.uniq)
    expect(catalog.catalog.fetch("assets")).not_to be_empty
    expect(catalog.catalog.fetch("relations")).not_to be_empty
    expect(catalog.catalog.fetch("assets")).to all(include("sources", "responsibilities", "attributes"))
  end

  it "exports a JSON-compatible representation without mutating the source catalog" do
    expect(JSON.parse(catalog.to_json)).to eq(catalog.as_json)
  end

  it "exposes assignment state and distinguishes reviewed, published, and deployed revisions" do
    exported = catalog.as_json
    resource = exported.fetch("assets").first

    expect(resource.fetch("responsibility_states")).to include("owner" => "assigned", "steward" => "unassigned")
    expect(exported).to include(
      "source_revision_state" => "published",
      "published_source_revision" => catalog.catalog.fetch("reviewed_source_revision"),
      "deployed_source_revision" => "unknown"
    )
  end

  it "pins every GitHub line anchor to the reviewed source revision" do
    expect(catalog.catalog.fetch("github_source_ref")).to eq(catalog.catalog.fetch("reviewed_source_revision"))
    expect(catalog.catalog.fetch("assets").flat_map { |item| item.fetch("sources") }.map { |source| source.fetch("url") })
      .to all(include("/blob/#{catalog.catalog.fetch('reviewed_source_revision')}/"))
    expect(catalog.as_json.fetch("assets").flat_map { |item| item.fetch("source_evidence") }.map { |source| source.fetch("reviewed_line_range_state") })
      .to all(eq("valid"))
  end

  it "reports working-tree source drift separately from published and deployed revisions" do
    report = catalog.as_json.fetch("source_revision_report")

    expect(report).to include(
      "published_state" => "published",
      "published_source_revision" => catalog.catalog.fetch("reviewed_source_revision"),
      "deployed_source_revision" => "unknown",
      "deployment_relation" => "unknown"
    )
    states = report.fetch("asset_source_states").values.flatten.map { |source| source.fetch("local_state") }
    expect(states).to include("changed_since_review")
    expect(states).to all(be_in(%w[matches_reviewed_revision changed_since_review]))
  end

  it "reports a stale line range instead of hiding the source asset" do
    data = catalog.catalog.deep_dup
    source = data.fetch("assets").first.fetch("sources").first
    source["end_line"] = 99_999
    source["url"] = source.fetch("url").sub(/#L\d+-L\d+\z/, "#L3-L99999")

    evidence = described_class.new(data).as_json.fetch("assets").first.fetch("source_evidence").first

    expect(evidence).to include("reviewed_line_range_state" => "out_of_bounds", "local_state" => "line_range_out_of_bounds")
  end

  it "preserves unknown ownership separately from unassigned roles" do
    data = catalog.catalog.deep_dup
    data.fetch("assets").first.fetch("responsibilities")["steward"] = "Unknown"

    states = described_class.new(data).as_json.fetch("assets").first.fetch("responsibility_states")

    expect(states).to include("owner" => "assigned", "steward" => "unknown", "custodian" => "unassigned")
  end

  it "rejects duplicate or non-canonical asset identities" do
    data = catalog.catalog.deep_dup
    data.fetch("assets").last["id"] = data.fetch("assets").first.fetch("id")

    expect { described_class.new(data) }.to raise_error(described_class::InvalidCatalog, "resource IDs must be unique")

    data.fetch("assets").last["id"] = "not canonical"
    expect { described_class.new(data) }.to raise_error(described_class::InvalidCatalog, "resource IDs must be canonical")
  end

  it "rejects relations to unknown assets and unsupported relation types" do
    data = catalog.catalog.deep_dup
    data.fetch("relations").first["to"] = "missing/object"

    expect { described_class.new(data) }.to raise_error(described_class::InvalidCatalog, /invalid relation/)
  end

  it "rejects mismatched line anchors and reports missing source files without deleting the asset" do
    data = catalog.catalog.deep_dup
    source = data.fetch("assets").first.fetch("sources").first
    source["url"] = source.fetch("url").sub("#L3-L53", "#L4-L53")

    expect { described_class.new(data) }.to raise_error(described_class::InvalidCatalog, /source URL and line range must match/)

    revision = data.fetch("reviewed_source_revision")
    source["url"] = "https://github.com/just3ws/media-pipeline/blob/#{revision}/missing.rb#L1-L2"
    source["path"] = "missing.rb"
    source["start_line"] = 1
    source["end_line"] = 2
    evidence = described_class.new(data).as_json.fetch("assets").first.fetch("source_evidence").first
    expect(evidence).to include("immutable_state" => "missing_at_reviewed_revision", "local_state" => "missing_locally")
    expect(evidence.fetch("reviewed_line_range_state")).to eq("unavailable")
  end

  it "rejects incomplete responsibility and curated or harvested metadata" do
    data = catalog.catalog.deep_dup
    data.fetch("assets").first.fetch("responsibilities")["owner"] = ""
    expect { described_class.new(data) }.to raise_error(described_class::InvalidCatalog, /owner responsibility is required/)

    data = catalog.catalog.deep_dup
    data.fetch("assets").first.fetch("attributes").delete("harvested")
    expect { described_class.new(data) }.to raise_error(described_class::InvalidCatalog, /separate curated and harvested values/)
  end

  it "rejects workflow contract drift against the registered flow definition" do
    data = catalog.catalog.deep_dup
    contract = data.fetch("assets").find { |asset| asset.fetch("type") == "workflow_contract" }
    contract.dig("attributes", "harvested")["contract_version"] = 99

    expect { described_class.new(data) }.to raise_error(described_class::InvalidCatalog, /contract version drift/)
  end
end
