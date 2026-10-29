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

    it "does not publish operator-blocked assets" do
      asset = MediaAsset.create!(
        media_target: target,
        filename: File.basename(temp_video.path),
        file_path: temp_video.path,
        status: :blocked,
        title: "Title review required"
      )

      expect(YoutubeClient).not_to receive(:new)
      described_class.new.perform(asset.id)

      expect(asset.reload.status).to eq("blocked")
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
      allow(client_double).to receive(:playlist_contains_video?).and_return(false)
      allow(client_double).to receive(:add_playlist_item)
      allow(SiteSyncService).to receive(:sync_asset!)

      job.perform(asset.id)

      asset.reload
      expect(asset.status).to eq("processed")
      expect(asset.video_id).to eq("yt_published_456")
      expect(asset.media_asset_events.where(event_type: "uploaded_to_youtube")).to exist
    end

    it "keeps an uploaded asset retryable when playlist insertion fails" do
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
      client = instance_double(YoutubeClient)
      allow(YoutubeClient).to receive(:new).and_return(client)
      allow(client).to receive(:upload_video).and_return({ "id" => "yt_published_456" })
      allow(client).to receive(:upload_caption)
      allow(client).to receive(:playlist_contains_video?).and_return(false)
      playlist_attempts = 0
      allow(client).to receive(:add_playlist_item) do
        playlist_attempts += 1
        raise "playlist unavailable" if playlist_attempts == 1

        { "id" => "playlist_item_123" }
      end
      allow(SiteSyncService).to receive(:sync_asset!)

      expect { job.perform(asset.id) }.to raise_error("playlist unavailable")

      expect(asset.reload.status).to eq("failed")
      expect(asset.video_id).to eq("yt_published_456")
      expect(asset.youtube_playlist_id).to be_nil
      expect(client).to have_received(:upload_video).once

      job.perform(asset.id)

      expect(asset.reload.status).to eq("processed")
      expect(asset.youtube_playlist_id).to eq("PLTest123")
      expect(client).to have_received(:upload_video).once
      expect(client).to have_received(:upload_caption).once
      expect(client).to have_received(:add_playlist_item).twice
    end

    it "marks a playlist item present after an ambiguous prior insert without inserting again" do
      asset = MediaAsset.create!(
        media_target: target,
        filename: File.basename(temp_video.path),
        file_path: temp_video.path,
        status: :enriched,
        video_id: "yt_existing_789",
        title: "Already Uploaded"
      )
      job = described_class.new
      allow(job).to receive(:stage_working_file).and_return(temp_video.path)
      allow(job).to receive(:mirror_and_release)
      allow(job).to receive(:release_working_file)
      client = instance_double(YoutubeClient)
      allow(YoutubeClient).to receive(:new).and_return(client)
      allow(client).to receive(:playlist_contains_video?).with("PLTest123", "yt_existing_789").and_return(true)
      allow(client).to receive(:add_playlist_item)
      allow(SiteSyncService).to receive(:sync_asset!)

      job.perform(asset.id)

      expect(asset.reload.status).to eq("processed")
      expect(asset.youtube_playlist_id).to eq("PLTest123")
      expect(client).to have_received(:playlist_contains_video?).once
      expect(client).not_to have_received(:add_playlist_item)
    end
  end
end
