# frozen_string_literal: true

require "rails_helper"

RSpec.describe PanoramicDiagramRenderer do
  subject(:renderer) { described_class.new }

  it "renders authoritative SVG diagram with all 19 nodes and gate decisions" do
    svg = renderer.to_svg

    expect(svg).to include("<svg id=\"bpmn-svg-canvas\"")
    expect(svg).to include("LANE 1: INGRESS &amp; HYDRATION AIRLOCK")
    expect(svg).to include("LANE 2: LOCAL METAL GPU STT &amp; ENRICHMENT")
    expect(svg).to include("LANE 3: MULTI-PLAYLIST ROUND-ROBIN DISPATCH")
    expect(svg).to include("LANE 4: QUOTA-GATED PUBLISHING, SOVEREIGN ARCHIVE")

    # Gateway Diamonds
    expect(svg).to include("id=\"node-content_identity\"")
    expect(svg).to include("id=\"node-title_review\"")
    expect(svg).to include("id=\"node-round_robin_gate\"")
    expect(svg).to include("id=\"node-quota_gate\"")

    # Gate Decision Labels & Paths
    expect(svg).to include("entry: round_robin_gate")
    expect(svg).to include("exit: candidate selected (FIFO)")
    expect(svg).to include("error/noop")
    expect(svg).to include("entry: quota_gate")
    expect(svg).to include("exit: quota available")
    expect(svg).to include("error: quota")
    expect(svg).to include("entry: content_identity")
    expect(svg).to include("exit: unique content")
    expect(svg).to include("entry: title_review_gate")
    expect(svg).to include("exit: title approved")

    # Terminal and Offramp Nodes
    expect(svg).to include("id=\"node-round_robin_noop\"")
    expect(svg).to include("id=\"node-quota_hold\"")
    expect(svg).to include("id=\"node-review_hold\"")
    expect(svg).to include("id=\"node-duplicate\"")
    expect(svg).to include("id=\"node-operator_cancel\"")
    expect(svg).to include("id=\"node-worker_interrupt\"")
    expect(svg).to include("id=\"node-end\"")
  end

  it "generates client-side node metadata for interactive introspection" do
    data = renderer.client_nodes_data

    expect(data.keys.size).to eq(19)
    expect(data["round_robin_gate"]["kind"]).to eq("gateway")
    expect(data["round_robin_gate"]["checkpoints"]).to eq(["publication.round_robin_gate"])
    expect(data["round_robin_gate"]["gate_decisions"]["exit"].first["condition"]).to eq(
      "exit: candidate selected in intra-playlist FIFO order"
    )
    expect(data["round_robin_noop"]["kind"]).to eq("endEvent")
  end

  it "delegates canonical Mermaid generation to the flow definition" do
    mermaid = renderer.to_mermaid

    expect(mermaid).to include("flowchart TD")
    expect(mermaid).to include("round_robin_gate")
    expect(mermaid).to include("round_robin_noop")
  end

  it "formats the gate decision matrix with entry, exit, and error across all gateways" do
    matrix = renderer.gate_decision_matrix

    expect(matrix.keys).to contain_exactly(
      "content_identity", "title_review", "round_robin_gate", "quota_gate"
    )
    expect(matrix["round_robin_gate"]["entry"]["identifier"]).to eq("entry")
    expect(matrix["round_robin_gate"]["exit"].first["condition"]).to include("intra-playlist FIFO order")
    expect(matrix["round_robin_gate"]["error"].first["condition"]).to include("noop recorded")
  end
end
