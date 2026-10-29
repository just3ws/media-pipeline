# frozen_string_literal: true

require "rails_helper"
require "open3"

RSpec.describe "Media Pipeline (mp-*) CLI Suite", type: :cli do
  let(:bin_dir) { Rails.root.join("bin") }

  describe "bin/mp dispatcher" do
    it "outputs usage information with --help" do
      stdout, stderr, status = Open3.capture3("#{bin_dir}/mp", "--help")
      expect(status.success?).to be true
      expect(stdout).to include("Usage: mp <command> [options]")
      expect(stdout).to include("status")
      expect(stdout).to include("backup")
      expect(stdout).to include("scan")
      expect(stdout).to include("verify")
    end
  end

  describe "bin/mp-status" do
    it "outputs help flag information" do
      stdout, stderr, status = Open3.capture3("#{bin_dir}/mp-status", "--help")
      expect(status.success?).to be true
      expect(stdout).to include("Usage: mp status [options]")
    end

    it "supports --compact pulse format" do
      stdout, stderr, status = Open3.capture3("#{bin_dir}/mp-status", "--compact")
      expect(status.success?).to be true
      expect(stdout).to match(/Queues: (?:\d+ staged, )?(?:\d+ hydrating, )?\d+ pending/)
    end

    it "supports --json format" do
      stdout, stderr, status = Open3.capture3("#{bin_dir}/mp-status", "--json")
      expect(status.success?).to be true
      parsed = JSON.parse(stdout)
      expect(parsed["service"]).to eq("media-pipeline")
    end

    it "supports --tsv format" do
      stdout, stderr, status = Open3.capture3("#{bin_dir}/mp-status", "--tsv")
      expect(status.success?).to be true
      expect(stdout).to include("SECTION\tKEY\tVALUE\tDETAILS")
      expect(stdout).to include("queue\tpending\t")
    end
  end

  describe "bin/mp-assets" do
    it "outputs help flag information" do
      stdout, stderr, status = Open3.capture3("#{bin_dir}/mp-assets", "--help")
      expect(status.success?).to be true
      expect(stdout).to include("Usage: mp assets [options]")
    end

    it "outputs assets in TSV format by default" do
      stdout, stderr, status = Open3.capture3("#{bin_dir}/mp-assets", "--limit", "2")
      expect(status.success?).to be true
      expect(stdout).to include("ID\tSTATUS\tTARGET\tVIDEO_ID\tUPDATED_AT\tTITLE\tLESSONS_LEARNED")
    end
  end

  describe "bin/mp-backup" do
    it "outputs help flag information" do
      stdout, stderr, status = Open3.capture3("#{bin_dir}/mp-backup", "--help")
      expect(status.success?).to be true
      expect(stdout).to include("Usage: mp backup [options]")
    end
  end

  describe "bin/mp-scan" do
    it "outputs help flag information" do
      stdout, stderr, status = Open3.capture3("#{bin_dir}/mp-scan", "--help")
      expect(status.success?).to be true
      expect(stdout).to include("Usage: mp scan [options]")
    end
  end

  describe "bin/mp-sync" do
    it "outputs help flag information" do
      stdout, stderr, status = Open3.capture3("#{bin_dir}/mp-sync", "--help")
      expect(status.success?).to be true
      expect(stdout).to include("Usage: mp sync [options]")
    end
  end

  describe "bin/mp-swiftbar" do
    it "outputs help flag information" do
      stdout, stderr, status = Open3.capture3("#{bin_dir}/mp-swiftbar", "--help")
      expect(status.success?).to be true
      expect(stdout).to include("Usage: mp swiftbar, mp-swiftbar, or just3ws-media-pipeline-swiftbar [options]")
    end
  end

  describe "bin/mp-sync-drive" do
    it "outputs help flag information" do
      stdout, stderr, status = Open3.capture3("#{bin_dir}/mp-sync-drive", "--help")
      expect(status.success?).to be true
      expect(stdout).to include("Usage: mp-sync-drive [options]")
    end
  end

  describe "bin/mp-verify" do
    it "outputs help flag information" do
      stdout, stderr, status = Open3.capture3("#{bin_dir}/mp-verify", "--help")
      expect(status.success?).to be true
      expect(stdout).to include("Usage: mp verify [options]")
    end
  end
end
