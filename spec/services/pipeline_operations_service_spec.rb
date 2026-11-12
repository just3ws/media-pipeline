# frozen_string_literal: true

require "rails_helper"

RSpec.describe PipelineOperationsService do
  let(:target) do
    MediaTarget.create!(slug: "ramblin-amblin", series_name: "Ramblin' & Amblin'", playlist_id: "PLTest123")
  end
  let(:temp_file) do
    Tempfile.new(["op-test", ".mp4"]).tap do |f|
      f.write("video content bytes")
      f.flush
    end
  end

  after do
    temp_file.close!
  end

  describe ".queue_report" do
    before do
      MediaAsset.create!(
        media_target: target,
        filename: "failed_resumable.mp4",
        file_path: temp_file.path,
        file_size_bytes: 1000,
        status: :failed,
        error_message: "SSL_read: (null)",
        youtube_upload_session_url: "https://upload.example.com/session/123",
        transcript_text: "Sample transcript text",
        transcript_vtt: "WEBVTT\n\n00:00.000 --> 00:05.000\nSample transcript text"
      )
      MediaAsset.create!(
        media_target: target,
        filename: "blocked_title.mp4",
        file_path: temp_file.path,
        file_size_bytes: 1000,
        status: :blocked,
        error_message: "Title review required: Curated title matches another asset title."
      )
    end

    it "aggregates queue metrics, failed assets with strategies, and blocked assets with categories" do
      report = described_class.queue_report

      expect(report[:counts][:failed]).to eq(1)
      expect(report[:counts][:blocked]).to eq(1)

      failed_item = report[:failed].first
      expect(failed_item[:filename]).to eq("failed_resumable.mp4")
      expect(failed_item[:has_upload_session]).to be true
      expect(failed_item[:recovery_strategy]).to eq(:resume_upload)
      expect(failed_item[:suggested_command]).to match(/mp retry/)

      blocked_item = report[:blocked].first
      expect(blocked_item[:filename]).to eq("blocked_title.mp4")
      expect(blocked_item[:reason_category]).to eq(:title_review)
      expect(blocked_item[:suggested_command]).to match(/mp titles review/)
    end
  end

  describe ".retry_asset" do
    it "resumes publication directly, moves master to enriched/, and sets status to enriched when a failed asset has an upload session URL" do
      base_dir = Dir.mktmpdir("ops-spec")
      failed_dir = File.join(base_dir, "ramblin-amblin", "failed")
      FileUtils.mkdir_p(failed_dir)
      video_file = File.join(failed_dir, "failed_upload.mp4")
      err_log = File.join(failed_dir, "failed_upload.mp4.error.log")
      File.write(video_file, "video content bytes")
      File.write(err_log, "error details")

      asset = MediaAsset.create!(
        media_target: target,
        filename: "failed_upload.mp4",
        file_path: video_file,
        file_size_bytes: 19,
        status: :failed,
        error_message: "SSL_read: (null)",
        youtube_upload_session_url: "https://upload.example.com/session/456",
        transcript_text: "Transcript",
        transcript_vtt: "WEBVTT\n\n00:00.000 --> 00:05.000\nTranscript"
      )

      expect { described_class.retry_asset(asset.id) }
        .to have_enqueued_job(PublishMediaAssetJob).with(asset.id)

      asset.reload
      expect(asset.status).to eq("enriched")
      expect(asset.error_message).to be_nil
      expect(asset.file_path).to end_with("/ramblin-amblin/enriched/failed_upload.mp4")
      expect(File.exist?(asset.file_path)).to be true
      expect(File.exist?(err_log)).to be false
      expect(asset.media_asset_events.where(event_type: "publication_retry_enqueued")).to exist
    ensure
      FileUtils.rm_rf(base_dir) if base_dir
    end

    it "dispatches publication when asset is already enriched" do
      asset = MediaAsset.create!(
        media_target: target,
        filename: "enriched_asset.mp4",
        file_path: temp_file.path,
        file_size_bytes: 1000,
        status: :enriched
      )

      expect { described_class.retry_asset(asset.id) }
        .to have_enqueued_job(PublishMediaAssetJob).with(asset.id)
    end

    it "queues hydration when asset failed without upload session or transcripts" do
      asset = MediaAsset.create!(
        media_target: target,
        filename: "failed_intake.mp4",
        file_path: temp_file.path,
        file_size_bytes: 1000,
        status: :failed,
        error_message: "Corrupt frame"
      )

      expect { described_class.retry_asset(asset.id) }
        .to have_enqueued_job(HydrateMediaAssetJob).with(asset.id)

      expect(asset.reload).to be_hydrating
    end

    it "refuses to retry an asset with a pending cancellation" do
      asset = MediaAsset.create!(
        media_target: target,
        filename: "canceled_asset.mp4",
        file_path: temp_file.path,
        file_size_bytes: 1000,
        status: :failed,
        cancel_requested_at: Time.current
      )

      expect do
        described_class.retry_asset(asset.id)
      end.to raise_error(ArgumentError, /cancellation/)
    end
  end

  describe ".resume_publishing" do
    it "resumes paused queues and enqueues publish dispatch" do
      expect { described_class.resume_publishing }
        .to have_enqueued_job(PublishDispatchJob)
    end
  end
end
