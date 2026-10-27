# frozen_string_literal: true

require "rails_helper"

RSpec.describe PublishMediaAssetJob, type: :job do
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
    it "defers asset back to :enriched when quota cooldown is active" do
      asset = MediaAsset.create!(
        media_target: target,
        filename: File.basename(temp_video.path),
        file_path: temp_video.path,
        status: :enriched,
        title: "Test Enriched Asset"
      )

      allow(YoutubeQuotaService).to receive(:in_cooldown?).and_return(true)

      described_class.new.perform(asset.id)

      asset.reload
      expect(asset.status).to eq("enriched")
      expect(asset.error_message).to include("quota")
      expect(asset.media_asset_events.where(event_type: "quota_deferred")).to exist
    end

    it "publishes enriched asset to YouTube, archives master, and marks processed" do
      asset = MediaAsset.create!(
        media_target: target,
        filename: File.basename(temp_video.path),
        file_path: temp_video.path,
        status: :enriched,
        title: "Ready For YouTube",
        transcript_text: "Transcript",
        transcript_vtt: "WEBVTT\n"
      )

      job = described_class.new
      allow(job).to receive(:stage_working_file).and_return(temp_video.path)
      allow(job).to receive(:mirror_and_release)
      allow(job).to receive(:release_working_file)

      client_double = instance_double(YoutubeClient)
      allow(YoutubeClient).to receive(:new).and_return(client_double)
      allow(client_double).to receive(:upload_video).and_return({ "id" => "yt_published_456" })
      allow(client_double).to receive(:upload_caption)
      allow(client_double).to receive(:add_playlist_item)
      allow(SiteSyncService).to receive(:sync_asset!)

      job.perform(asset.id)

      asset.reload
      expect(asset.status).to eq("processed")
      expect(asset.video_id).to eq("yt_published_456")
      expect(asset.media_asset_events.where(event_type: "uploaded_to_youtube")).to exist
    end
  end
end
