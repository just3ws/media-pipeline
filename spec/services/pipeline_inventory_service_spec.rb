# frozen_string_literal: true

require "rails_helper"

RSpec.describe PipelineInventoryService do
  let!(:target) do
    MediaTarget.create!(
      slug: "ramblin-amblin",
      series_name: "Ramblin' & Amblin'",
      playlist_id: "PLNtb969T2-l0N27e7gU6V2T9Q-wF-z0Lp",
      archetype: "freeform_field_notes"
    )
  end

  let!(:processed_asset) do
    MediaAsset.create!(
      media_target: target,
      filename: "VID_20261021_092920616.mp4",
      status: :processed,
      file_size_bytes: 206_349_216,
      duration_seconds: 182,
      video_id: "z_YNc4EIqUg",
      title: "Ramblin Test Video"
    )
  end

  let!(:pending_asset) do
    MediaAsset.create!(
      media_target: target,
      filename: "VID_20261023_110619912.mp4",
      status: :pending,
      file_size_bytes: 3_203_284_000
    )
  end

  describe ".system_manifest" do
    it "assembles database records and filesystem queues into inventory items" do
      manifest = described_class.system_manifest
      expect(manifest.size).to be >= 2

      processed_item = manifest.find { |i| i.filename == processed_asset.filename }
      expect(processed_item).not_to be_nil
      expect(processed_item.status).to eq("processed")
      expect(processed_item.youtube_url).to eq("https://youtu.be/z_YNc4EIqUg")
      expect(processed_item.human_size).to include("MB")
    end
  end

  describe ".audit_source" do
    let(:tmp_source_dir) { Dir.mktmpdir("source_audit_spec") }

    after do
      FileUtils.rm_rf(tmp_source_dir)
    end

    it "identifies processed assets with YouTube URLs" do
      file = File.join(tmp_source_dir, processed_asset.filename)
      File.write(file, "0" * processed_asset.file_size_bytes)

      results = described_class.audit_source(tmp_source_dir)
      match = results.find { |r| r.filename == processed_asset.filename }

      expect(match.classification).to eq(:processed)
      expect(match.details).to include("https://youtu.be/z_YNc4EIqUg")
    end

    it "identifies unseen assets that need to be uploaded" do
      unseen_file = File.join(tmp_source_dir, "NEW_UNSEEN_001.mp4")
      File.write(unseen_file, "sample data")

      results = described_class.audit_source(tmp_source_dir)
      match = results.find { |r| r.filename == "NEW_UNSEEN_001.mp4" }

      expect(match.classification).to eq(:unseen)
      expect(match.details).to include("Needs upload")
    end

    it "detects name collisions when filename matches but byte size differs" do
      collision_file = File.join(tmp_source_dir, processed_asset.filename)
      File.write(collision_file, "tiny collision text")

      results = described_class.audit_source(tmp_source_dir)
      match = results.find { |r| r.filename == processed_asset.filename }

      expect(match.classification).to eq(:collision)
      expect(match.details).to include("Filename collision")
    end
  end

  describe ".manifest_to_tsv" do
    it "generates clean TSV with tab delimiters" do
      manifest = described_class.system_manifest.first(2)
      tsv = described_class.manifest_to_tsv(manifest)

      expect(tsv).to include("ID\tSTATUS\tTARGET\tFILENAME")
      expect(tsv).to include("VID_20261021_092920616.mp4")
    end
  end

  describe ".audit_to_tsv" do
    it "formats source audit comparison as tab-separated values" do
      results = [
        described_class::SourceAuditItem.new(
          source_path: "/tmp/sample.mp4",
          filename: "sample.mp4",
          file_size_bytes: 1024,
          classification: :unseen,
          matched_item: nil,
          details: "Needs upload"
        )
      ]
      tsv = described_class.audit_to_tsv(results)
      expect(tsv).to include("FILENAME\tCLASSIFICATION\tSIZE_BYTES")
      expect(tsv).to include("sample.mp4\tUNSEEN\t1024")
    end
  end

  describe ".manifest_to_csv" do
    it "generates valid CSV with headers and data" do
      manifest = described_class.system_manifest.first(2)
      csv = described_class.manifest_to_csv(manifest)

      expect(csv).to include("Filename,Original Filename,Status")
      expect(csv).to include("VID_20261021_092920616.mp4")
    end
  end
end
