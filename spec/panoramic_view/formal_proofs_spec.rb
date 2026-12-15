# frozen_string_literal: true

require "rails_helper"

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

  it "writes a passing proof_certificate.json across all SMT-LIB2 theorems" do
    cert = harness.run_all
    expect(cert["status"]).to eq("PROVED")
    expect(cert["proved_count"]).to eq(cert["total_count"])
    expect(cert["total_count"]).to be >= 4
  end
end
