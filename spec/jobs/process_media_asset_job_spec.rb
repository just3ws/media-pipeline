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
    it "defers (not fails) the asset when staging hits transient backpressure" do
      asset = MediaAsset.create!(
        media_target: target,
        filename: File.basename(temp_video.path),
        file_path: temp_video.path,
        status: :pending
      )

      allow_any_instance_of(described_class).to receive(:stage_working_file)
        .and_raise(described_class::StagingDeferred, "WIP limit exceeded: 1 active download already in staging.")

      expect { described_class.new.perform(asset.id) }
        .to have_enqueued_job(described_class).with(asset.id)

      asset.reload
      expect(asset.status).to eq("pending")
      expect(asset.error_message).to be_nil
    end

    it "skips processing if video is already uploaded" do
      asset = MediaAsset.create!(
        media_target: target,
        filename: File.basename(temp_video.path),
        file_path: temp_video.path,
        status: :uploaded,
        video_id: "already_uploaded_123"
      )

      expect_any_instance_of(described_class).not_to receive(:stage_working_file)
      described_class.new.perform(asset.id)

      asset.reload
      expect(asset.status).to eq("processed")
    end

    it "skips audio extraction and Whisper STT when transcript already exists" do
      asset = MediaAsset.create!(
        media_target: target,
        filename: File.basename(temp_video.path),
        file_path: temp_video.path,
        status: :pending,
        transcript_text: "Existing transcript text",
        transcript_vtt: "WEBVTT\n\n00:00:00.000 --> 00:00:05.000\nExisting transcript text\n"
      )

      job = described_class.new
      allow(job).to receive(:stage_working_file).and_return(temp_video.path)
      allow(job).to receive(:extract_audio)
      allow(job).to receive(:transcribe_audio)
      allow(job).to receive(:mirror_and_release)

      client_double = instance_double(YoutubeClient)
      allow(YoutubeClient).to receive(:new).and_return(client_double)
      allow(client_double).to receive(:upload_video).and_return({ "id" => "yt_test_id" })
      allow(client_double).to receive(:upload_caption)
      allow(client_double).to receive(:add_playlist_item)
      allow(SiteSyncService).to receive(:sync_asset!)

      expect(job).not_to receive(:extract_audio)
      expect(job).not_to receive(:transcribe_audio)

      job.perform(asset.id)

      asset.reload
      expect(asset.video_id).to eq("yt_test_id")
      expect(asset.media_asset_events.where(event_type: "transcription_reused")).to exist
    end

    it "preserves manual pre-flight title and description during metadata resolution" do
      asset = MediaAsset.create!(
        media_target: target,
        filename: "VID_20261026_112233.mp4",
        file_path: temp_video.path,
        status: :pending,
        title: "Operator Pre-Flight Custom Title",
        description: "Operator custom pre-flight description text.",
        tags: ["craftsmanship", "systems"],
        privacy: "unlisted"
      )

      job = described_class.new
      metadata = job.send(:resolve_metadata, asset, target, {}, { text: "Spoken hook text that should not override custom title" })

      expect(metadata[:title]).to eq("Operator Pre-Flight Custom Title")
      expect(metadata[:description]).to eq("Operator custom pre-flight description text.")
      expect(metadata[:tags]).to eq(%w[craftsmanship systems])
      expect(metadata[:privacy]).to eq("unlisted")
    end
  end
end
