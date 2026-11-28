# frozen_string_literal: true

require "rails_helper"
require "open3"

RSpec.describe "Panoramic View Formal Proofs" do
  let(:smt_path) { Rails.root.join("docs/proofs/panoramic_view.smt2") }

  it "verifies all SMT-LIB2 proof obligations return unsat under Z3" do
    z3_bin = [ENV["Z3_BIN"], "/opt/homebrew/bin/z3", "/usr/local/bin/z3", "/usr/bin/z3"].compact.find { |p| File.executable?(p) }
    skip "z3 SMT solver not installed" unless z3_bin

    stdout, stderr, status = Open3.capture3(z3_bin, smt_path.to_s)
    expect(status.success?).to be(true), "z3 failed: #{stderr}"

    verdicts = stdout.lines.map(&:strip).select { |l| %w[sat unsat unknown].include?(l) }
    expect(verdicts.size).to eq(6)
    expect(verdicts).to all(eq("unsat"))
  end

  it "verifies concrete gateway decision-totality across canonical Panoramic YAML flows" do
    PanoramicD2Renderer::DEFAULT_FLOW_IDS.each do |flow_id|
      definition = PanoramicFlowRegistry.fetch(flow_id)
      expect(definition.gateways).not_to be_empty

      definition.gateways.each do |gateway|
        outgoing = definition.flows_from(gateway["id"])
        has_exit = outgoing.any? { |f| f["condition"].to_s.start_with?("exit:") }
        has_error = outgoing.any? { |f| f["condition"].to_s.start_with?("error:") }

        expect(has_exit).to be(true), "#{flow_id}:#{gateway["id"]} missing exit: transition"
        expect(has_error).to be(true), "#{flow_id}:#{gateway["id"]} missing error: transition"
      end
    end
  end
end
