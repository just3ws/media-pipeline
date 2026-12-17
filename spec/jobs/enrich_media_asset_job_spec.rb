# frozen_string_literal: true

require "rails_helper"

RSpec.describe EnrichMediaAssetJob, type: :job do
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
      asset = MediaAsset.create!(editorial_review_required: false,
        media_target: target,
        filename: File.basename(temp_video.path),
        file_path: temp_video.path,
        status: :pending
      )
      asset.record_event!("hydration_completed", from_status: "hydrating", to_status: "pending")

      allow_any_instance_of(described_class).to receive(:stage_working_file)
        .and_raise(MediaStaging::StagingDeferred, "WIP limit exceeded: 1 active download already in enrich staging.")

      expect { described_class.new.perform(asset.id) }
        .to have_enqueued_job(described_class).with(asset.id)

      asset.reload
      expect(asset.status).to eq("pending")
      expect(asset.error_message).to be_nil
    end

    it "enriches asset to :enriched and moves master without touching YoutubeClient" do
      allow(VideoAutoGradeService).to receive(:grade).and_return({ "overall" => { "score" => "good" } })
      asset = MediaAsset.create!(editorial_review_required: false,
        media_target: target,
        filename: File.basename(temp_video.path),
        file_path: temp_video.path,
        status: :pending
      )
      asset.record_event!("hydration_completed", from_status: "hydrating", to_status: "pending")

      job = described_class.new
      allow(job).to receive(:stage_working_file) { asset.reload.file_path }
      allow(job).to receive(:extract_audio).and_return("/tmp/test.wav")
      allow(job).to receive(:transcribe_audio).and_return({
        text: "These spoken field notes explore software craftsmanship, practical automation, careful system design, reliable testing, community experience, and the decisions that help teams build maintainable software over time.",
        vtt: "WEBVTT\n\n00:00:00.000 --> 00:00:05.000\nSpoken field notes\n"
      })
      allow(VideoTitleCurationService).to receive(:curate).and_return(
        VideoTitleCurationService::Result.new(
          title: "Practical Software Craftsmanship | Ramblin' & Amblin' | Oct 26, 2026",
          topic: "Practical Software Craftsmanship",
          status: "generated",
          reason: nil
        )
      )
      allow(job).to receive(:release_working_file)
      allow(AssetVectorIndexService).to receive(:index_asset!)

      # Invariant: EnrichMediaAssetJob must NEVER invoke YoutubeClient
      expect(YoutubeClient).not_to receive(:new)
      expect { job.perform(asset.id) }.to have_enqueued_job(PublishDispatchJob)

      asset.reload
      expect(asset.status).to eq("enriched")
      expect(asset.transcript_text).to include("craftsmanship")
      expect(asset.media_asset_events.where(event_type: "enrichment_completed")).to exist

      run_id = PanoramicTrailService.latest_run_id(asset)
      points = asset.media_asset_events.where(event_type: "panoramic_checkpoint").map { |event| event.details.dig("pv") }
      local_transcription = points.select { |point| point["run_id"] == run_id && point["point_id"] == "transcription.local.ztranscribe" }
      expect(local_transcription.map { |point| point["outcome"] }).to eq(%w[entry exit])
      expect(local_transcription.last).to include("engine" => "ztranscribe", "words" => be > 0, "vtt_present" => true)
      expect(local_transcription.to_json).not_to include(asset.transcript_text)
    end

    it "holds sparse transcripts for title review without dispatching publication" do
      asset = MediaAsset.create!(editorial_review_required: false,
        media_target: target,
        filename: File.basename(temp_video.path),
        file_path: temp_video.path,
        status: :pending
      )
      asset.record_event!("hydration_completed", from_status: "hydrating", to_status: "pending")
      job = described_class.new
      allow(job).to receive(:stage_working_file) { asset.reload.file_path }
      allow(job).to receive(:extract_audio).and_return("/tmp/test.wav")
      allow(job).to receive(:transcribe_audio).and_return({ text: "A fragment without a clear subject.", vtt: "WEBVTT" })
      allow(VideoScreencapAnalysisService).to receive(:analyze).and_return({
        "schema_version" => 1,
        "status" => "complete",
        "source_sha256" => "a" * 64,
        "analyzed_frame_count" => 6,
        "topic_candidate" => "A Quiet Winter Drive",
        "description_candidate" => "A steady ride past snowy streets and a city highway.",
        "visual_summary" => "Snowy streets pass by in late afternoon light.",
        "confidence" => "medium",
        "frame_observations" => []
      })
      allow(job).to receive(:release_working_file)
      allow(AssetVectorIndexService).to receive(:index_asset!)

      expect { job.perform(asset.id) }.not_to have_enqueued_job(PublishDispatchJob)

      expect(asset.reload).to have_attributes(status: "blocked")
      expect(asset.error_message).to include("Sparse transcript")
      expect(asset.title).to start_with("A Quiet Winter Drive | Ramblin' & Amblin' |")
      expect(asset.description).to include("Visual overview:", "snowy streets and a city highway")
      expect(asset.sidecar_data.dig("visual_screencap_analysis", "status")).to eq("complete")
      expect(asset.media_asset_events.where(event_type: "title_review_required")).to exist
    end

    it "re-transcribes an incomplete saved transcript before title review" do
      allow(VideoAutoGradeService).to receive(:grade).and_return({ "overall" => { "score" => "good" } })
      asset = MediaAsset.create!(editorial_review_required: false,
        media_target: target,
        filename: File.basename(temp_video.path),
        file_path: temp_video.path,
        status: :pending,
        transcript_text: "A fragment without context.",
        transcript_vtt: "WEBVTT\n"
      )
      asset.record_event!("hydration_completed", from_status: "hydrating", to_status: "pending")
      job = described_class.new
      allow(job).to receive(:stage_working_file) { asset.reload.file_path }
      allow(job).to receive(:extract_audio).and_return("/tmp/test.wav")
      refreshed = Array.new(50, "context").join(" ")
      allow(job).to receive(:transcribe_audio).and_return({ text: refreshed, vtt: "WEBVTT\n" })
      allow(VideoTitleCurationService).to receive(:curate).and_return(
        VideoTitleCurationService::Result.new(
          title: "Reliable Software Practices | Ramblin' & Amblin' | Oct 26, 2026",
          topic: "Reliable Software Practices",
          status: "generated"
        )
      )
      allow(job).to receive(:release_working_file)
      allow(AssetVectorIndexService).to receive(:index_asset!)

      expect(job).to receive(:extract_audio).with(a_string_ending_with(File.basename(temp_video.path))).and_return("/tmp/test.wav")
      expect(job).to receive(:transcribe_audio).with("/tmp/test.wav", target)
        .and_return({ text: refreshed, vtt: "WEBVTT\n" })
      expect { job.perform(asset.id) }.to have_enqueued_job(PublishDispatchJob)
      expect(asset.reload.transcript_text).to eq(refreshed)
    end

    it "fails enrichment instead of publishing when transcription fails" do
      asset = MediaAsset.create!(editorial_review_required: false,
        media_target: target,
        filename: File.basename(temp_video.path),
        file_path: temp_video.path,
        status: :pending
      )
      asset.record_event!("hydration_completed", from_status: "hydrating", to_status: "pending")
      job = described_class.new
      allow(job).to receive(:stage_working_file) { asset.reload.file_path }
      allow(job).to receive(:extract_audio).and_return("/tmp/test.wav")
      allow(job).to receive(:transcribe_audio).and_raise("ztranscribe executable is unavailable")
      allow(job).to receive(:release_working_file)
      allow(AssetVectorIndexService).to receive(:index_asset!)

      expect { job.perform(asset.id) }.to raise_error("ztranscribe executable is unavailable")

      expect(asset.reload.status).to eq("failed")
      expect(asset.transcript_text).to be_blank
    end

    it "preserves manual pre-flight title and description during metadata resolution" do
      asset = MediaAsset.create!(editorial_review_required: false,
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
