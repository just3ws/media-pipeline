# frozen_string_literal: true

require "rails_helper"

RSpec.describe ProcessMediaAssetJob, type: :job do
  let(:target) do
    MediaTarget.create!(
      slug: "ramblin-amblin",
      series_name: "Ramblin' & Amblin'",
      playlist_id: "PLTest123"
    )
  end

  let(:temp_video) do
    file = Tempfile.new(["test_video", ".mp4"])
    file.write("simulated mp4 payload")
    file.flush
    file
  end

  after do
    temp_video.close
    temp_video.unlink
  end

  describe "#perform" do
    it "skips processing if video is already processed" do
      asset = MediaAsset.create!(
        media_target: target,
        filename: File.basename(temp_video.path),
        file_path: temp_video.path,
        status: :processed,
        video_id: "already_uploaded_123"
      )

      expect(EnrichMediaAssetJob).not_to receive(:perform_now)
      expect(PublishMediaAssetJob).not_to receive(:perform_later)
      described_class.new.perform(asset.id)
    end

    it "routes unenriched assets to EnrichMediaAssetJob" do
      asset = MediaAsset.create!(
        media_target: target,
        filename: File.basename(temp_video.path),
        file_path: temp_video.path,
        status: :pending
      )

      expect(EnrichMediaAssetJob).to receive(:perform_now).with(asset.id)
      described_class.new.perform(asset.id)
    end

    it "routes enriched assets to PublishMediaAssetJob" do
      asset = MediaAsset.create!(
        media_target: target,
        filename: File.basename(temp_video.path),
        file_path: temp_video.path,
        status: :enriched
      )

      expect(PublishMediaAssetJob).to receive(:perform_later).with(asset.id)
      described_class.new.perform(asset.id)
    end
  end
end
