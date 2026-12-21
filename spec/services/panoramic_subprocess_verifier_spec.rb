# frozen_string_literal: true

require "rails_helper"

RSpec.describe PanoramicSubprocessVerifier do
  before do
    # The proof's contracts run here; the user's zdots mirror and host services do not.
    allow(File).to receive(:exist?).and_call_original
    allow(File).to receive(:exist?).with(described_class::ZDOTS_MIRROR_PATH).and_return(true)
    allow(ZtranscribeSubsystemHealthService).to receive(:check).and_return({
      status: :healthy,
      layers: {
        silicon: { status: :ok },
        binaries: { status: :ok },
        weights: { status: :ok },
        context_engine: { status: :ok },
        telemetry: { status: :ok }
      }
    })
  end

  describe ".prove!" do
    it "executes all 5 subprocess proof suites and verifies end-to-end contracts" do
      result = described_class.prove!(verbose: false)

      expect(result[:status]).to eq("verified"), result[:proofs].reject { |proof| proof[:status] == "passed" }.inspect
      expect(result[:proofs].size).to eq(5)
      expect(result[:proofs].map { |p| p[:status] }.uniq).to eq(["passed"]), result[:proofs].reject { |proof| proof[:status] == "passed" }.inspect
    end
  end
end
