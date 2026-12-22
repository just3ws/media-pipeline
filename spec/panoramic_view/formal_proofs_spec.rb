# frozen_string_literal: true

require "rails_helper"
require "tmpdir"

RSpec.describe "PanoramicView Formal Proofs", type: :model do
  let(:generator) { PanoramicView::SmtGenerator.new }
  let(:harness) { PanoramicView::ProofHarness.new }

  def collect_runtime_aasm_edges
    observed = []
    MediaAsset.aasm.events.each do |event|
      event.transitions.each do |tr|
        Array(tr.from).each do |from_state|
          asset = MediaAsset.new(filename: "trace_probe.mp4", status: from_state.to_s)
          next unless asset.aasm.may_fire_event?(event.name)

          observed << "#{from_state}->#{tr.to}"
        end
      end
    end
    observed.uniq.sort
  end

  before do
    skip "Z3_NOT_INSTALLED (install via: brew install z3)" unless harness.z3_available?
    @observed_edges = collect_runtime_aasm_edges
    generator.generate_all(observed_edges: @observed_edges)
  end

  it "proves FK dependency graph is a strict DAG (sat)" do
    result = harness.verify_file(Rails.root.join("docs/proofs/01_fk_dag_acyclicity.smt2"))
    expect(result["passed"]).to be(true), "Expected sat model, got #{result.inspect}"
    expect(result["verdicts"]).to eq(["sat"])
  end

  it "proves FSM zero-deadlock and zero-duplicate side effects (unsat)" do
    result = harness.verify_file(Rails.root.join("docs/proofs/02_fsm_termination_and_invariants.smt2"))
    expect(result["passed"]).to be(true), "Expected unsat, got #{result.inspect}"
    expect(result["verdicts"]).to eq(["unsat"])
  end

  it "proves CLI and Strong Parameters mutex contracts (unsat)" do
    result = harness.verify_file(Rails.root.join("docs/proofs/03_cli_and_strong_params_mutex.smt2"))
    expect(result["passed"]).to be(true), "Expected unsat, got #{result.inspect}"
    expect(result["verdicts"]).to eq(["unsat"])
  end

  it "proves trace-to-model conformance delta = 0 (unsat)" do
    result = harness.verify_file(Rails.root.join("docs/proofs/04_trace_conformance.smt2"))
    expect(result["passed"]).to be(true), "Expected unsat (delta = 0), got #{result.inspect}"
    expect(result["verdicts"]).to eq(["unsat"])
  end

  it "proves every discovered HTTP, job, GraphQL, and MCP write surface maps to a pillar flow" do
    result = harness.verify_file(Rails.root.join("docs/proofs/05_panoramic_surface_mapping.smt2"))
    expect(result["passed"]).to be(true), "Expected unsat surface mapping proof, got #{result.inspect}"
    expect(result["verdicts"]).to eq(["unsat"])
    expect(result["source_sha256"]).to match(/\A[0-9a-f]{64}\z/)
    expect(result["model_input_sha256"]).to match(/\A[0-9a-f]{64}\z/)
  end

  it "accepts a satisfiable base model followed by unsatisfiable counterexample obligations" do
    result = harness.verify_file(Rails.root.join("docs/proofs/panoramic_intent_realization.smt2"))

    expect(result["passed"]).to be(true), "Expected one base model and seven closed counterexamples, got #{result.inspect}"
    expect(result["verdicts"]).to eq(["sat", *Array.new(7, "unsat")])
  end

  it "finds a counterexample when a discovered job has no flow mapping" do
    allow(PanoramicFlowPillar).to receive(:discover_application_jobs).and_return(["UnmappedProofJob"])
    allow(PanoramicFlowPillar).to receive(:discover_mutating_routes).and_return([])
    allow(PanoramicFlowPillar).to receive(:discover_graphql_mutations).and_return([])
    proof = generator.render_all.fetch("05_panoramic_surface_mapping.smt2")

    Dir.mktmpdir("panoramic-proof") do |directory|
      path = Pathname.new(directory).join("05_panoramic_surface_mapping.smt2")
      path.write(proof)
      result = harness.verify_file(path)
      expect(result["verdicts"]).to eq(["sat"])
      expect(result["passed"]).to be(false)
    end
  end

  it "writes a passing proof_certificate.json across all SMT-LIB2 theorems" do
    Dir.mktmpdir("panoramic-cert") do |directory|
      cert_path = Pathname.new(directory).join("proof_certificate.json")
      temp_harness = PanoramicView::ProofHarness.new(certificate_path: cert_path)
      cert = temp_harness.run_all
      expect(cert_path).to be_file
      expect(JSON.parse(cert_path.read)).to eq(cert)
      expect(cert["status"]).to eq("PROVED")
      expect(cert["proved_count"]).to eq(cert["total_count"])
      expect(cert["total_count"]).to be >= 4
    end
  end
end
