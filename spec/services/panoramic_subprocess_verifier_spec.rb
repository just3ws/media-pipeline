# frozen_string_literal: true

require "rails_helper"

RSpec.describe PanoramicSubprocessVerifier do
  describe ".prove!" do
    it "executes all 5 subprocess proof suites and verifies end-to-end contracts" do
      result = described_class.prove!(verbose: false)

      expect(result[:status]).to eq("verified")
      expect(result[:proofs].size).to eq(5)
      expect(result[:proofs].map { |p| p[:status] }.uniq).to eq(["passed"])
    end
  end
end
