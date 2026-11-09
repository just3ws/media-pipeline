# frozen_string_literal: true

require "rails_helper"

RSpec.describe PanoramicSequenceSchedulerVerifier do
  describe ".audit_configuration" do
    it "audits the playlist_sequence in pipeline_stages.yml" do
      report = described_class.audit_configuration

      expect(report[:valid]).to be true
      expect(report[:configured_sequence]).to include("studio-workbench", "the-sound-above", "ramblin-amblin")
      expect(report[:configured_sequence].first).to eq("studio-workbench")
      expect(report[:configured_sequence].last).to eq("ramblin-amblin")
      expect(report[:errors]).to be_empty
    end
  end

  describe ".verify_current_system!" do
    it "verifies configuration and evaluation logs" do
      report = described_class.verify_current_system!

      expect(report["status"]).to eq("verified")
      expect(report["configuration"][:valid]).to be true
      expect(report["evaluation_audit"]["status"]).to be_in(%w[verified no_evaluations_recorded])
    end
  end

  describe ".prove_scheduling_capabilities!" do
    it "proves multi-playlist priority, fair-share rotation, FIFO, and NOOP absence" do
      report = described_class.prove_scheduling_capabilities!

      expect(report["status"]).to eq("verified")
      expect(report["assertions"].all? { |a| a[:passed] }).to be true
      expect(report["dispatched_sequence"].map { |s| s["target"] }).to eq(
        %w[p-workbench p-flagship p-chatty p-chatty p-chatty]
      )
      expect(report["selected_evaluations"]).to eq(5)
      expect(report["noop_evaluations"]).to be >= 5
    end
  end

  describe "BPMN process specification" do
    it "documents round-robin ring traversal and NOOP absence proof in media-pipeline.bpmn" do
      bpmn_path = Rails.root.join("docs/workflow/media-pipeline.bpmn")
      expect(File.exist?(bpmn_path)).to be true

      content = File.read(bpmn_path)
      expect(content).to include("EvaluateRoundRobinRing")
      expect(content).to include("RecordNoopAbsence")
      expect(content).to include("SelectIntraPlaylistFifo")
      expect(content).to include("CandidateAvailable")
    end
  end
end
