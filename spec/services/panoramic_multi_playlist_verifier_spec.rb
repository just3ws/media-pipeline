# frozen_string_literal: true

require "rails_helper"

RSpec.describe PanoramicMultiPlaylistVerifier do
  let!(:target_a) { MediaTarget.create!(slug: "playlist-a", series_name: "Playlist A", playlist_id: "PL_A") }
  let!(:target_b) { MediaTarget.create!(slug: "playlist-b", series_name: "Playlist B", playlist_id: "PL_B") }
  let!(:target_c) { MediaTarget.create!(slug: "playlist-c", series_name: "Playlist C", playlist_id: "PL_C") }

  let(:targets) { [target_a, target_b, target_c] }

  describe ".verify_sequence" do
    it "verifies a compliant ring traversal with empty playlist NOOPs and FIFO selections" do
      evaluations = [
        # Cycle 1: A selected
        {
          "ring_slot" => 1, "target_id" => target_a.id, "target_slug" => "playlist-a",
          "outcome" => "selected", "candidate_id" => 101, "candidate_title" => "A Video 1",
          "enriched_count" => 2, "evaluated_at" => 2.minutes.ago.iso8601
        },
        # Cycle 2: B NOOP, C selected
        {
          "ring_slot" => 1, "target_id" => target_b.id, "target_slug" => "playlist-b",
          "outcome" => "noop", "candidate_id" => nil, "candidate_title" => nil,
          "enriched_count" => 0, "evaluated_at" => 90.seconds.ago.iso8601
        },
        {
          "ring_slot" => 2, "target_id" => target_c.id, "target_slug" => "playlist-c",
          "outcome" => "selected", "candidate_id" => 201, "candidate_title" => "C Video 1",
          "enriched_count" => 1, "evaluated_at" => 60.seconds.ago.iso8601
        },
        # Cycle 3: Loop wraps to A -> A selected
        {
          "ring_slot" => 1, "target_id" => target_a.id, "target_slug" => "playlist-a",
          "outcome" => "selected", "candidate_id" => 102, "candidate_title" => "A Video 2",
          "enriched_count" => 1, "evaluated_at" => 30.seconds.ago.iso8601
        }
      ]

      report = described_class.verify_sequence(evaluations, targets: targets)

      expect(report["status"]).to eq("verified")
      expect(report["audited_evaluations_count"]).to eq(4)
      expect(report["selected_count"]).to eq(3)
      expect(report["noop_count"]).to eq(1)
      expect(report["violations"]).to be_empty
      expect(report["assertions"].all? { |a| a["passed"] }).to be true
    end

    it "detects and reports when the ring sequence order is violated" do
      evaluations = [
        { "target_id" => target_a.id, "target_slug" => "playlist-a", "outcome" => "selected", "candidate_id" => 101 },
        # Jumping to target_c instead of target_b
        { "target_id" => target_c.id, "target_slug" => "playlist-c", "outcome" => "selected", "candidate_id" => 201 }
      ]

      report = described_class.verify_sequence(evaluations, targets: targets)

      expect(report["status"]).to eq("violation_detected")
      expect(report["violations"].first).to include("Ring order broke")
      expect(report["assertions"].find { |a| a["name"] == "ring_sequence_order" }["passed"]).to be false
    end

    it "flags a violation if an empty playlist NOOP was recorded with an enriched candidate" do
      evaluations = [
        {
          "target_id" => target_a.id, "target_slug" => "playlist-a",
          "outcome" => "noop", "candidate_id" => 999, "enriched_count" => 1
        }
      ]

      report = described_class.verify_sequence(evaluations, targets: targets)

      expect(report["status"]).to eq("violation_detected")
      expect(report["violations"].first).to include("Invalid NOOP on target playlist-a")
    end

    it "returns an empty verified report when no evaluations exist yet" do
      report = described_class.verify_sequence([], targets: targets)

      expect(report["status"]).to eq("no_evaluations_recorded")
      expect(report["audited_evaluations_count"]).to eq(0)
    end
  end
end
