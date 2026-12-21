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

  let(:tmp_dir) { Dir.mktmpdir("publish_job_test") }
  let(:asset_source_path) do
    path = File.join(tmp_dir, "target", "processing", File.basename(temp_video.path))
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, "simulated source media")
    path
  end

  after do
    temp_video.close
    temp_video.unlink
    FileUtils.rm_rf(tmp_dir)
  end

  describe "caption identity" do
    it "does not treat captions on the superseded video as captions on the correction" do
      asset = MediaAsset.create!(editorial_review_required: false, media_target: target,
        filename: File.basename(temp_video.path), file_path: asset_source_path, status: :processed)
      asset.record_event!("captions_uploaded", details: { "video_id" => "old_video_id" })

      job = described_class.new
      expect(job.send(:captions_uploaded_for_video?, asset, "old_video_id")).to be(true)
      expect(job.send(:captions_uploaded_for_video?, asset, "corrected_video_id")).to be(false)
    end
  end

  describe "archive identity" do
    it "moves the canonical master without copying the staged payload" do
      allow(PipelineConfigService).to receive(:archive_base).and_return(tmp_dir)
      asset = MediaAsset.create!(editorial_review_required: false, media_target: target, filename: File.basename(temp_video.path), file_path: asset_source_path, status: :enriched)
      inode = File.stat(asset_source_path).ino
      described_class.new.send(:mirror_and_release, asset, target, temp_video.path)
      expect(File.read(asset.reload.file_path)).to eq("simulated source media")
      expect(File.stat(asset.file_path).ino).to eq(inode)
      expect(File).not_to exist(asset_source_path)
    end

    it "preserves both masters when the archive destination already exists" do
      allow(PipelineConfigService).to receive(:archive_base).and_return(tmp_dir)
      asset = MediaAsset.create!(editorial_review_required: false, media_target: target, filename: File.basename(temp_video.path), file_path: asset_source_path, status: :enriched)
      destination = File.join(tmp_dir, target.slug, "processed", Time.now.strftime("%Y-%m"), asset.filename)
      FileUtils.mkdir_p(File.dirname(destination))
      File.write(destination, "different master")
      expect { described_class.new.send(:mirror_and_release, asset, target, temp_video.path) }.to raise_error(IOError, /already exists/)
      expect(File.read(destination)).to eq("different master")
      expect(File).to exist(asset_source_path)
    end
  end

  describe "#perform" do
    it "declares AI episode uploads as synthetic media" do
      asset = MediaAsset.new(sidecar_data: {
        "episode_release" => { "policy_id" => EpisodeAutomatedPipelineReleasePolicyService::POLICY_ID }
      })

      expect(described_class.new.send(:contains_synthetic_media?, asset, target)).to be(true)
    end

    it "blocks publication until a required editorial review clears" do
      asset = MediaAsset.create!(
        editorial_review_required: true,
        media_target: target,
        filename: File.basename(temp_video.path),
        file_path: asset_source_path,
        status: :enriched,
        transcript_text: "A verified transcript with enough words to meet the publication contract.",
        transcript_vtt: "WEBVTT\n\n"
      )
      expect(YoutubeClient).not_to receive(:new)

      described_class.new.perform(asset.id)

      expect(asset.reload.status).to eq("blocked")
      expect(asset.error_message).to include("Editorial review required")
      expect(asset.media_asset_events.where(event_type: "editorial_review_required")).to exist
    end

    before do
      allow(YoutubeQuotaService).to receive(:can_afford?).and_return(true)
      allow(YoutubeQuotaService).to receive(:in_cooldown?).and_return(false)
      allow(PostPublishDispatcher).to receive(:dispatch!).and_return({})
    end

    it "defers asset back to :enriched when quota cooldown is active" do
      asset = MediaAsset.create!(editorial_review_required: false,
        media_target: target,
        filename: File.basename(temp_video.path),
        file_path: asset_source_path,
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
      asset = MediaAsset.create!(editorial_review_required: false,
        media_target: target,
        filename: File.basename(temp_video.path),
        file_path: asset_source_path,
        status: :blocked,
        title: "Title review required"
      )

      expect(YoutubeClient).not_to receive(:new)
      described_class.new.perform(asset.id)

      expect(asset.reload.status).to eq("blocked")
    end

    it "publishes enriched asset to YouTube, archives master, and marks processed" do
      asset = MediaAsset.create!(editorial_review_required: false,
        media_target: target,
        filename: File.basename(temp_video.path),
        file_path: asset_source_path,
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
      allow(client_double).to receive(:upload_video) do |*_args, **kwargs|
        callback = kwargs.fetch(:on_progress)
        callback.call(bytes_confirmed: 50, total_bytes: 1_000, progress_percent: 5, complete: false)
        callback.call(bytes_confirmed: 59, total_bytes: 1_000, progress_percent: 5, complete: false)
        callback.call(bytes_confirmed: 99, total_bytes: 1_000, progress_percent: 9, complete: false)
        callback.call(bytes_confirmed: 100, total_bytes: 1_000, progress_percent: 10, complete: false)
        callback.call(bytes_confirmed: 1_000, total_bytes: 1_000, progress_percent: 100, complete: true)
        { "id" => "yt_published_456" }
      end
      allow(client_double).to receive(:get_video).and_return({ "snippet" => { "title" => "Ready For YouTube" } })
      allow(client_double).to receive(:upload_caption)
      allow(client_double).to receive(:playlist_contains_video?).and_return(false)
      allow(client_double).to receive(:add_playlist_item)
      allow(SiteSyncService).to receive(:sync_asset!).and_return(true)
      allow(CanonicalTranscriptionEnqueueService).to receive(:enqueue).and_return(:submitted)

      job.perform(asset.id)

      asset.reload
      expect(asset.status).to eq("processed")
      expect(asset.video_id).to eq("yt_published_456")
      expect(asset.media_asset_events.where(event_type: "uploaded_to_youtube")).to exist
      expect(PostPublishDispatcher).to have_received(:dispatch!).with(asset, run_id: anything)

      run_id = PanoramicTrailService.latest_run_id(asset)
      points = asset.media_asset_events.where(event_type: "panoramic_checkpoint").map { |event| event.details.dig("pv") }
      canonical_enqueue = points.reverse.find { |point| point["run_id"] == run_id && point["point_id"] == "transcription.canonical_enqueue" }
      expect(canonical_enqueue).to include("outcome" => "exit", "component_status" => "submitted")
      expect(points).to include(include("run_id" => run_id, "point_id" => "publication.complete", "outcome" => "exit"))
      %w[publication.audio_conditioning publication.profanity_bleep_render publication.youtube_upload
        publication.captions_sync publication.playlist_sync publication.archive_mirror].each do |point_id|
        expect(points).to include(include("run_id" => run_id, "point_id" => point_id, "boundary_role" => "ingress"))
        expect(points).to include(include("run_id" => run_id, "point_id" => point_id, "boundary_role" => "egress"))
      end
      upload_progress = points.select do |point|
        point["run_id"] == run_id && point["point_id"] == "publication.youtube_upload" && point["outcome"] == "progress"
      end
      expect(upload_progress.map { |point| point["progress_percent"] }).to eq([5, 10, 100])
      expect(upload_progress.last).to include("bytes_confirmed" => 1_000, "total_bytes" => 1_000,
        "component_status" => "upload_acknowledged")
      expect(upload_progress.flat_map(&:keys)).not_to include("session_url", "authorization", "access_token")
    end

    it "publishes silent footage without transcript, captions, or futile transcription retries after a paired bypass" do
      asset = MediaAsset.create!(editorial_review_required: false,
        media_target: target,
        filename: File.basename(temp_video.path),
        file_path: asset_source_path,
        status: :enriched,
        title: "Intentional Silent Footage",
        transcript_text: nil,
        transcript_vtt: nil,
        error_message: "ffmpeg audio extraction failed: no stream",
        sidecar_data: { "publication_guard_overrides" => [{ "rule" => "missing_audio_and_transcription", "active" => true }] }
      )
      asset.record_event!("publication_guard_bypassed", details: { "rule" => "missing_audio_and_transcription" })

      job = described_class.new
      allow(job).to receive(:stage_working_file).and_return(temp_video.path)
      allow(job).to receive(:mirror_and_release)
      allow(job).to receive(:release_working_file)
      client = instance_double(YoutubeClient)
      allow(YoutubeClient).to receive(:new).and_return(client)
      allow(client).to receive(:upload_video).and_return({ "id" => "yt_silent_456" })
      allow(client).to receive(:get_video).and_return({ "snippet" => { "title" => "Intentional Silent Footage" } })
      allow(client).to receive(:playlist_contains_video?).and_return(true)
      allow(client).to receive(:upload_caption)
      allow(SiteSyncService).to receive(:sync_asset!).and_return(true)
      expect(CanonicalTranscriptionEnqueueService).not_to receive(:enqueue)

      job.perform(asset.id)

      expect(asset.reload.status).to eq("processed")
      expect(client).not_to have_received(:upload_caption)
      expect(asset.media_asset_events.where(event_type: "captions_uploaded")).not_to exist
      expect(asset.media_asset_events.where(event_type: "canonical_transcription_skipped")).to exist
    end

    it "keeps an uploaded asset retryable when playlist insertion fails" do
      asset = MediaAsset.create!(editorial_review_required: false,
        media_target: target,
        filename: File.basename(temp_video.path),
        file_path: asset_source_path,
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
      allow(client).to receive(:get_video).and_return({ "snippet" => { "title" => "Ready For YouTube" } })
      allow(client).to receive(:upload_caption)
      allow(client).to receive(:playlist_contains_video?).and_return(false)
      playlist_attempts = 0
      allow(client).to receive(:add_playlist_item) do
        playlist_attempts += 1
        raise "playlist unavailable" if playlist_attempts == 1

        { "id" => "playlist_item_123" }
      end
      allow(SiteSyncService).to receive(:sync_asset!).and_return(true)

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

    it "keeps a published asset failed and retryable when site sync fails" do
      asset = MediaAsset.create!(editorial_review_required: false,
        media_target: target,
        filename: File.basename(temp_video.path),
        file_path: asset_source_path,
        status: :enriched,
        video_id: "yt_existing_789",
        title: "Ready For YouTube"
      )
      job = described_class.new
      allow(job).to receive(:stage_working_file).and_return(temp_video.path)
      allow(job).to receive(:mirror_and_release)
      allow(job).to receive(:release_working_file)
      allow(asset).to receive(:transition_queue_dir!).and_return(temp_video.path)
      client = instance_double(YoutubeClient)
      allow(YoutubeClient).to receive(:new).and_return(client)
      allow(client).to receive(:get_video).and_return({ "snippet" => { "title" => "Ready For YouTube" } })
      allow(client).to receive(:playlist_contains_video?).and_return(true)
      sync_attempts = 0
      allow(SiteSyncService).to receive(:sync_asset!) do
        sync_attempts += 1
        raise SiteSyncService::SyncError, "site unavailable" if sync_attempts == 1

        true
      end
      expect(client).not_to receive(:upload_video)

      expect { job.perform(asset.id) }.to raise_error(SiteSyncService::SyncError, "site unavailable")

      expect(asset.reload.status).to eq("failed")
      expect(asset.video_id).to eq("yt_existing_789")
      expect(asset.media_asset_events.where(event_type: "failed", to_status: "failed")).to exist

      job.perform(asset.id)

      expect(asset.reload.status).to eq("processed")
      expect(sync_attempts).to eq(2)
    end

    it "keeps a published asset failed when the archive root is unavailable" do
      asset = MediaAsset.create!(editorial_review_required: false,
        media_target: target,
        filename: File.basename(temp_video.path),
        file_path: asset_source_path,
        status: :enriched,
        video_id: "yt_existing_789",
        title: "Ready For YouTube"
      )
      missing_root = File.join(Dir.tmpdir, "missing-media-pipeline-archive-#{SecureRandom.hex(6)}")
      allow(PipelineConfigService).to receive(:archive_base).and_return(missing_root)
      job = described_class.new
      allow(job).to receive(:stage_working_file).and_return(temp_video.path)
      allow(job).to receive(:release_working_file)
      allow(asset).to receive(:transition_queue_dir!).and_return(temp_video.path)
      client = instance_double(YoutubeClient)
      allow(YoutubeClient).to receive(:new).and_return(client)
      allow(client).to receive(:get_video).and_return({ "snippet" => { "title" => "Ready For YouTube" } })
      allow(client).to receive(:playlist_contains_video?).and_return(true)
      expect(SiteSyncService).not_to receive(:sync_asset!)

      expect { job.perform(asset.id) }.to raise_error(/archive root is unavailable/i)

      expect(asset.reload.status).to eq("failed")
      expect(asset.video_id).to eq("yt_existing_789")
      expect(asset.media_asset_events.where(event_type: "cloud_mirrored_and_released")).not_to exist
      expect(File).to exist(asset.file_path)
      archive_error = asset.media_asset_events.where(event_type: "panoramic_checkpoint").map { |event| event.details.dig("pv") }
        .find { |point| point["point_id"] == "publication.archive_mirror" && point["boundary_role"] == "error" }
      expect(archive_error).to include("outcome" => "error", "reason_code" => "publication_step_failed")
    end

    it "does not clear an expired upload session or start a replacement upload" do
      asset = MediaAsset.create!(editorial_review_required: false,
        media_target: target,
        filename: File.basename(temp_video.path),
        file_path: asset_source_path,
        file_size_bytes: File.size(asset_source_path),
        status: :failed,
        title: "Ready For YouTube",
        transcript_text: "Transcript",
        transcript_vtt: "WEBVTT\n",
        youtube_upload_session_url: "https://www.googleapis.com/upload/youtube/v3/videos?upload_id=expired"
      )
      job = described_class.new
      allow(job).to receive(:stage_working_file).and_return(temp_video.path)
      allow(job).to receive(:release_working_file)
      allow(asset).to receive(:transition_queue_dir!).and_return(temp_video.path)
      client = instance_double(YoutubeClient)
      allow(YoutubeClient).to receive(:new).and_return(client)
      allow(client).to receive(:upload_video).and_raise(YoutubeClient::UploadSessionExpiredError, "upload outcome is ambiguous")

      expect { job.perform(asset.id) }.not_to raise_error

      expect(asset.reload.status).to eq("failed")
      expect(asset.video_id).to be_nil
      expect(asset.youtube_upload_session_url).to be_present
      expect(asset.error_message).to include("upload outcome is ambiguous")
      expect(client).to have_received(:upload_video).once
      expect(asset.media_asset_events.where(event_type: "upload_outcome_ambiguous")).to exist
    end

    it "marks a playlist item present after an ambiguous prior insert without inserting again" do
      asset = MediaAsset.create!(editorial_review_required: false,
        media_target: target,
        filename: File.basename(temp_video.path),
        file_path: asset_source_path,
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
      allow(client).to receive(:get_video).and_return({ "snippet" => { "title" => "Already Uploaded" } })
      allow(client).to receive(:playlist_contains_video?).with("PLTest123", "yt_existing_789").and_return(true)
      allow(client).to receive(:add_playlist_item)
      allow(SiteSyncService).to receive(:sync_asset!).and_return(true)

      job.perform(asset.id)

      expect(asset.reload.status).to eq("processed")
      expect(asset.youtube_playlist_id).to eq("PLTest123")
      expect(client).to have_received(:playlist_contains_video?).once
      expect(client).not_to have_received(:add_playlist_item)
    end

    it "completes both sidecar playlists without reinserting an existing membership" do
      video_id = "yt_existing_789"
      asset = MediaAsset.create!(editorial_review_required: false,
        media_target: target,
        filename: File.basename(temp_video.path),
        file_path: asset_source_path,
        status: :enriched,
        video_id: video_id,
        title: "Already Uploaded",
        sidecar_data: { "playlist_ids" => ["PLConference", "PLArchive", "PLConference"] }
      )
      job = described_class.new
      allow(job).to receive(:stage_working_file).and_return(temp_video.path)
      allow(job).to receive(:mirror_and_release)
      allow(job).to receive(:release_working_file)
      client = instance_double(YoutubeClient)
      allow(YoutubeClient).to receive(:new).and_return(client)
      allow(client).to receive(:get_video).and_return({ "snippet" => { "title" => asset.title } })
      expect(client).to receive(:playlist_contains_video?).with("PLConference", video_id).once.and_return(true)
      expect(client).to receive(:playlist_contains_video?).with("PLArchive", video_id).once.and_return(false)
      expect(client).to receive(:add_playlist_item).with("PLArchive", video_id).once
      allow(SiteSyncService).to receive(:sync_asset!).and_return(true)

      job.perform(asset.id)

      expect(asset.reload.status).to eq("processed")
      expect(asset.youtube_playlist_id).to eq("PLConference")
    end

    it "fails closed if ztranscribe transcription is missing or empty" do
      asset = MediaAsset.create!(editorial_review_required: false,
        media_target: target,
        filename: File.basename(temp_video.path),
        file_path: asset_source_path,
        status: :enriched,
        title: "Missing Transcript",
        transcript_text: nil,
        transcript_vtt: nil
      )
      job = described_class.new
      allow(job).to receive(:stage_working_file).and_return(temp_video.path)
      allow(job).to receive(:release_working_file)

      expect { job.perform(asset.id) }.to raise_error(/ztranscribe transcription is required/)
      expect(asset.reload.status).to eq("failed")
      expect(asset.error_message).to include("ztranscribe transcription is required")
    end

    it "rejects malformed metadata before calling the upload API" do
      asset = MediaAsset.create!(editorial_review_required: false, media_target: target, filename: File.basename(temp_video.path),
        file_path: asset_source_path, status: :enriched, title: "Ready For YouTube",
        description: "Unsafe <markup>", transcript_text: "Transcript", transcript_vtt: "WEBVTT\n")
      job = described_class.new
      allow(job).to receive(:stage_working_file).and_return(temp_video.path)
      allow(job).to receive(:release_working_file)
      client = instance_double(YoutubeClient)
      allow(YoutubeClient).to receive(:new).and_return(client)
      expect(client).not_to receive(:upload_video)

      expect { job.perform(asset.id) }.to raise_error(MediaPublicationContract::Error, /description/)

      expect(asset.reload.status).to eq("failed")
      expect(asset.video_id).to be_nil
    end

    it "synchronizes a title edited during upload before completing publication" do
      asset = MediaAsset.create!(editorial_review_required: false, media_target: target, filename: File.basename(temp_video.path),
        file_path: asset_source_path, status: :enriched, title: "Old title",
        description: "Local description", tags: ["local"],
        transcript_text: "Transcript", transcript_vtt: "WEBVTT\n")
      job = described_class.new
      allow(job).to receive(:stage_working_file).and_return(temp_video.path)
      allow(job).to receive(:mirror_and_release)
      allow(job).to receive(:release_working_file)
      client = instance_double(YoutubeClient)
      allow(YoutubeClient).to receive(:new).and_return(client)
      allow(client).to receive(:upload_caption)
      allow(client).to receive(:upload_video) do
        asset.update!(title: "Libraries must remain public spaces")
        { "id" => "yt_published_456", "snippet" => { "title" => "Old title", "description" => "Upload description", "categoryId" => "28" } }
      end
      allow(client).to receive(:update_video).and_return({})
      allow(client).to receive(:playlist_contains_video?).and_return(true)
      allow(SiteSyncService).to receive(:sync_asset!).and_return(true)

      job.perform(asset.id)

      expect(client).to have_received(:update_video).with("yt_published_456", {
        "snippet" => { "title" => "Libraries must remain public spaces", "description" => "Upload description", "categoryId" => "28" }
      }).once
      expect(client).to have_received(:upload_video).once
      expect(asset.reload).to be_processed
      expect(asset.media_asset_events.where(event_type: "youtube_title_synced")).to exist
      expect(SiteSyncService).to have_received(:sync_asset!).with(have_attributes(title: "Libraries must remain public spaces"))
    end

    it "clears a stale conditioned upload session and re-conditions before uploading" do
      asset = MediaAsset.create!(
        editorial_review_required: false,
        media_target: target,
        filename: File.basename(temp_video.path),
        file_path: asset_source_path,
        status: :enriched,
        title: "Conditioned Resume Test",
        description: "Description",
        transcript_text: "Transcript",
        transcript_vtt: "WEBVTT\n",
        youtube_upload_session_url: "https://www.googleapis.com/upload/youtube/v3/videos?upload_id=stale"
      )
      asset.record_event!("audio_conditioned", details: { "preset" => "broadcast_level", "video_copy" => true })

      job = described_class.new
      allow(job).to receive(:stage_working_file).and_return(temp_video.path)
      allow(job).to receive(:mirror_and_release)
      allow(job).to receive(:release_working_file)
      allow(SiteSyncService).to receive(:sync_asset!).and_return(true)

      skipped = FieldAudioConditioningService::Result.new(path: temp_video.path, applied: false, preset: "broadcast_level", reason: "resuming_upload_session")
      conditioned = FieldAudioConditioningService::Result.new(path: temp_video.path, applied: true, preset: "broadcast_level", reason: "conditioned")
      allow(FieldAudioConditioningService).to receive(:prepare_upload_copy).and_return(skipped, conditioned)

      client = instance_double(YoutubeClient)
      allow(YoutubeClient).to receive(:new).and_return(client)
      allow(client).to receive(:upload_caption)
      allow(client).to receive(:playlist_contains_video?).and_return(true)
      allow(client).to receive(:upload_video).and_return({
        "id" => "yt_reconditioned_789",
        "snippet" => { "title" => "Conditioned Resume Test", "description" => "Description", "categoryId" => "28" }
      })

      job.perform(asset.id)

      expect(client).to have_received(:upload_video).with(temp_video.path, anything, session_url: nil, on_progress: anything)
      expect(asset.reload).to be_processed
      expect(asset.media_asset_events.where(event_type: "stale_conditioned_upload_session_cleared")).to exist
    end
  end
end
