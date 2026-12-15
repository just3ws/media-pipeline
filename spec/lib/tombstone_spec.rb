# frozen_string_literal: true

require "rails_helper"
require "tmpdir"

RSpec.describe Tombstone do
  it "records tombstone hits to JSONL and aggregates counts in the ledger" do
    Dir.mktmpdir do |dir|
      log_file = File.join(dir, "tombstones.jsonl")
      entry = described_class.hit(:legacy_v1_branch, reason: "check dead fallback", remove_after: "2027-01-15", log_path: log_file)

      expect(entry[:slug]).to eq("legacy_v1_branch")
      expect(entry[:remove_after]).to eq("2027-01-15")

      described_class.hit(:legacy_v1_branch, reason: "check dead fallback", remove_after: "2027-01-15", log_path: log_file)
      ledger = described_class.ledger(log_path: log_file)
      expect(ledger.dig("legacy_v1_branch", "hits")).to eq(2)
      expect(ledger.dig("legacy_v1_branch", "remove_after")).to eq("2027-01-15")
    end
  end
end
