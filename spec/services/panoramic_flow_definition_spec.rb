# frozen_string_literal: true

require "rails_helper"

RSpec.describe PanoramicFlowDefinition do
  it "uses the latest versioned contract for new runs" do
    expect(PanoramicFlowRegistry.default.flow_id).to eq("media-publication.v3")
    expect(PanoramicFlowRegistry.default.contract_version).to eq(3)
  end

  it "declares cancellation, interruption and duplicate terminal branches in v2" do
    definition = PanoramicFlowRegistry.fetch("media-publication.v2")
    end_nodes = definition.nodes.select { |node| node["kind"] == "endEvent" }.map { |node| node["id"] }

    expect(definition.expected_checkpoints).to include(
      "lifecycle.operator_cancel", "lifecycle.worker_interrupt", "intake.content_identity"
    )
    expect(end_nodes).to include("operator_cancel", "worker_interrupt", "duplicate")
  end

  it "defines the ideal flow stages and tracker checkpoints from one versioned contract" do
    definition = described_class.load

    expect(definition.flow_id).to eq("media-publication.v1")
    expect(definition.stages.map(&:first)).to include("local_transcription", "canonical_transcription")
    expect(definition.expected_checkpoints).to include(
      "transcription.audio.extract",
      "transcription.local.ztranscribe",
      "transcription.canonical_enqueue"
    )
  end

  it "rejects flow edges that reference unknown nodes" do
    definition = described_class.allocate
    allow(definition).to receive(:data).and_return({ "nodes" => [{ "id" => "start" }], "flows" => [{ "from" => "start", "to" => "missing" }] })
    allow(definition).to receive(:nodes).and_return([{ "id" => "start" }])
    allow(definition).to receive(:flows).and_return([{ "from" => "start", "to" => "missing" }])

    expect { definition.send(:validate!) }.to raise_error(ArgumentError, "Panoramic flow references an unknown node")
  end

  it "maps gate decisions with entry, exit, and error across all gateways in v3" do
    definition = PanoramicFlowRegistry.default
    gate_ids = definition.gateways.map { |g| g["id"] }

    expect(gate_ids).to contain_exactly(
      "content_identity", "av_grade_gate", "editorial_review_gate", "title_review", "round_robin_gate", "quota_gate",
      "profanity_confidence_gate", "profanity_editorial_gate"
    )

    expect(definition.expected_checkpoints).to include(
      "publication.audio_conditioning", "publication.profanity_bleep_render",
      "publication.youtube_upload", "publication.captions_sync",
      "publication.playlist_sync", "publication.archive_mirror"
    )

    rr_decisions = definition.gate_decisions_for("round_robin_gate")
    expect(rr_decisions["entry"]["identifier"]).to eq("entry")
    expect(rr_decisions["entry"]["checkpoints"]).to eq(["publication.round_robin_gate"])
    expect(rr_decisions["exit"].first["condition"]).to eq("exit: candidate selected in intra-playlist FIFO order")
    expect(rr_decisions["exit"].first["to_node_id"]).to eq("quota_gate")
    expect(rr_decisions["error"].first["condition"]).to eq("error: no candidate in target queue (noop recorded)")
    expect(rr_decisions["error"].first["to_node_id"]).to eq("round_robin_noop")

    quota_decisions = definition.gate_decisions_for("quota_gate")
    expect(quota_decisions["entry"]["checkpoints"]).to eq(["publication.quota_gate"])
    expect(quota_decisions["exit"].first["condition"]).to eq("exit: quota available")
    expect(quota_decisions["error"].first["condition"]).to eq("error: quota unavailable")

    content_decisions = definition.gate_decisions_for("content_identity")
    expect(content_decisions["entry"]["checkpoints"]).to eq(["intake.content_identity"])
    expect(content_decisions["exit"].first["condition"]).to eq("exit: unique content verified")
    expect(content_decisions["error"].first["condition"]).to eq("error: duplicate content")

    title_decisions = definition.gate_decisions_for("title_review")
    expect(title_decisions["entry"]["checkpoints"]).to eq(["enrichment.title_review_gate"])
    expect(title_decisions["exit"].first["condition"]).to eq("exit: title approved")
    expect(title_decisions["error"].first["condition"]).to eq("error: review required")
  end

  it "renders canonical Mermaid flowchart with gateways and decision flows" do
    mermaid = PanoramicFlowRegistry.default.to_mermaid

    expect(mermaid).to start_with("flowchart TD")
    expect(mermaid).to include("subgraph stage_publication [\"Publication\"]")
    expect(mermaid).to include("round_robin_gate{\"Round-robin priority ring candidate ready?\"}:::gatewayNode")
    expect(mermaid).to include("round_robin_noop(([\"Empty playlist NOOP absence proof recorded\"])):::noopNode")
    expect(mermaid).to include("quota_gate{\"Publication quota available?\"}:::gatewayNode")
    expect(mermaid).to include("-->|\"exit: candidate selected in intra-playlist FIFO order\"| quota_gate")
    expect(mermaid).to include("-->|\"error: no candidate in target queue (noop recorded)\"| round_robin_noop")
  end

  it "exports structured diagram data with full node metadata" do
    data = PanoramicFlowRegistry.default.to_diagram_data

    expect(data["flow_id"]).to eq("media-publication.v3")
    definition = PanoramicFlowRegistry.default
    expect(data["nodes"].size).to eq(definition.nodes.size)
    expect(data["flows"].size).to eq(definition.flows.size)
    expect(data["gate_decision_map"].keys).to contain_exactly(*definition.gateways.map { |gateway| gateway.fetch("id") })
  end
end
