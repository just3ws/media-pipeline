# frozen_string_literal: true

require "rails_helper"
require "fileutils"

RSpec.describe StagingPromotionService do
  let(:target) do
    MediaTarget.create!(
      slug: "ramblin-amblin",
      series_name: "Ramblin' & Amblin'",
      playlist_id: "PLNtb969T2-l0"
    )
  end

  let(:tmp_dir) { Dir.mktmpdir("staging_promo_test") }
  let(:staged_dir) { File.join(tmp_dir, target.slug, "staged") }
  let(:hydrating_dir) { File.join(tmp_dir, target.slug, "hydrating") }

  before do
    FileUtils.mkdir_p(staged_dir)
    FileUtils.mkdir_p(hydrating_dir)
    allow(PipelineConfigService).to receive(:local_base).and_return(tmp_dir)
    allow(PipelineConfigService).to receive(:cloud_base).and_return(nil)
  end

  after do
    FileUtils.rm_rf(tmp_dir)
  end

  describe ".parse_recording_date" do
    it "extracts camera timestamp from standard VID_YYYYMMDD_HHMMSS naming" do
      filename = "VID_20261026_121418509.mp4"
      time = described_class.parse_recording_date(filename)

      expect(time.year).to eq(2026)
      expect(time.month).to eq(10)
      expect(time.day).to eq(26)
      expect(time.hour).to eq(12)
      expect(time.min).to eq(14)
      expect(time.sec).to eq(18)
    end

    it "reads recorded_at from companion sidecar YAML if available" do
      video_path = File.join(staged_dir, "custom_talk.mp4")
      sidecar_path = File.join(staged_dir, "custom_talk.yml")
      File.write(video_path, "dummy video data")
      File.write(sidecar_path, { "recorded_at" => "2026-09-15T14:30:00Z" }.to_yaml)

      time = described_class.parse_recording_date("custom_talk.mp4", video_path)
      expect(time.year).to eq(2026)
      expect(time.month).to eq(9)
      expect(time.day).to eq(15)
    end
  end

  describe ".format_size" do
    it "formats bytes into human readable units" do
      expect(described_class.format_size(2.5.gigabytes)).to eq("2.50 GB")
      expect(described_class.format_size(450.megabytes)).to eq("450.0 MB")
      expect(described_class.format_size(12.kilobytes)).to eq("12.0 KB")
    end
  end

  describe ".promote" do
    let(:video_filename) { "VID_20261026_121418509.mp4" }
    let(:video_path) { File.join(staged_dir, video_filename) }
    let(:sidecar_path) { File.join(staged_dir, "VID_20261026_121418509.yml") }

    before do
      File.write(video_path, "test video payload")
      File.write(sidecar_path, { "notes" => "Staged field recording test" }.to_yaml)
    end

    it "promotes a staged recording and sidecars into hydrating before creating MediaAsset" do
      result = described_class.promote(filename: video_filename, target_slug: target.slug)

      expect(result[:status]).to eq("hydrating")
      expect(result[:filename]).to eq(video_filename)
      expect(result[:target_slug]).to eq(target.slug)

      # Verify file moved
      dest_video = File.join(hydrating_dir, video_filename)
      dest_sidecar = File.join(hydrating_dir, "VID_20261026_121418509.yml")

      expect(File.exist?(dest_video)).to be true
      expect(File.exist?(dest_sidecar)).to be true
      expect(File.exist?(video_path)).to be false

      # Verify MediaAsset record
      asset = MediaAsset.find_by(filename: video_filename)
      expect(asset).not_to be_nil
      expect(asset.status).to eq("hydrating")
      expect(asset.file_path).to eq(dest_video)
      expect(asset.recorded_at).not_to be_nil
      expect(asset.media_asset_events.where(event_type: "enqueued_from_staged").exists?).to be true
      expect(asset.media_asset_events.where(event_type: "enqueued_from_staged", to_status: "hydrating")).to exist
      expect { described_class.promote(filename: video_filename, target_slug: target.slug) }
        .not_to have_enqueued_job(HydrateMediaAssetJob)
    end

    it "removes redundant staged copy when asset is already processed and archived" do
      archive_dir = File.join(tmp_dir, target.slug, "processed", "2026-11")
      FileUtils.mkdir_p(archive_dir)
      archived_video = File.join(archive_dir, video_filename)
      File.write(archived_video, "archived content")

      MediaAsset.create!(
        media_target: target,
        filename: video_filename,
        file_path: archived_video,
        status: "processed",
        video_id: "yt_test_123"
      )

      expect(File.exist?(video_path)).to be true
      result = described_class.promote(filename: video_filename, target_slug: target.slug)

      expect(result[:already_promoted]).to be true
      expect(File.exist?(video_path)).to be false
      expect(File.exist?(sidecar_path)).to be false
      expect(File.exist?(archived_video)).to be true
    end
  end

  describe ".inspect_file" do
    let(:video_filename) { "VID_20261026_121418509.mp4" }
    let(:video_path) { File.join(staged_dir, video_filename) }
    let(:sidecar_path) { File.join(staged_dir, "VID_20261026_121418509.yml") }

    before do
      File.write(video_path, "sample payload data")
      File.write(sidecar_path, { "notes" => "Detailed walk notes" }.to_yaml)
    end

    it "returns formatted context and metadata for staged video" do
      report = described_class.inspect_file(filename: video_filename, file_path: video_path)

      expect(report).not_to be_nil
      expect(report[:filename]).to eq(video_filename)
      expect(report[:target_slug]).to eq(target.slug)
      expect(report[:recorded_date_formatted]).to include("2026")
      expect(report[:companion_sidecar]["notes"]).to eq("Detailed walk notes")
      expect(report[:available_targets]).not_to be_empty
    end
  end
end
