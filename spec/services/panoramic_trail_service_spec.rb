# frozen_string_literal: true

require "rails_helper"

RSpec.describe PanoramicTrailService do
  let(:target) do
    MediaTarget.create!(slug: "ramblin-amblin", series_name: "Ramblin' & Amblin'", playlist_id: "PLTest123")
  end
  let(:asset) do
    MediaAsset.create!(
      media_target: target,
      filename: "private-recording-name.mp4",
      file_path: "/private/recordings/private-recording-name.mp4",
      status: :pending
    )
  end

  describe ".sanitize_boundary_uri" do
    it "strips HTTP credentials and query strings before persisting boundary coordinates" do
      safe_uri = described_class.sanitize_boundary_uri("http://operator:secret@api.example.test/v1/upload?token=private#fragment")

      expect(safe_uri).to eq("http://api.example.test/v1/upload")
      expect(safe_uri).not_to include("operator", "secret", "token", "private")
    end

    it "rejects userinfo in non-HTTP boundary schemes" do
      expect(described_class.sanitize_boundary_uri("subprocess://user:secret@ztranscribe/ingress")).to be_nil
    end

    it "rejects malformed HTTP userinfo without raising" do
      expect(described_class.sanitize_boundary_uri("http://bad user:secret@api.example.test/path")).to be_nil
    end

    it "retains supported safe boundary coordinates" do
      expect(described_class.sanitize_boundary_uri("maildir://ramblin-amblin/pending")).to eq("maildir://ramblin-amblin/pending")
    end
  end

  describe ".start!" do
    it "records a stable run identity without file paths or transcript content" do
      run_id = described_class.start!(
        asset: asset,
        actor_kind: "filesystem_intake",
        intent_id: "process_media_for_publication",
        trigger: "pending_directory_detected"
      )

      event = asset.media_asset_events.find_by!(event_type: "panoramic_trail_started")
      expect(run_id).to match(/\A[0-9a-f-]{36}\z/)
      expect(event.details.dig("pv", "run_id")).to eq(run_id)
      run = PanoramicRun.find(run_id)
      expect(run).to have_attributes(
        journey_id: asset.panoramic_journey_id,
        workflow_id: "media-publication",
        flow_id: "media-publication.v3",
        run_class: "operational",
        status: "running"
      )
      expect(run.correlation_id).to match(/\A[0-9a-f-]{36}\z/)
      expect(run.correlation_id).not_to eq(run.id)
      expect(run.panoramic_observations.first.media_asset_event_id).to eq(event.id)
      expect(event.details.dig("pv", "point_id")).to eq("intake.detected")
      expect(event.details.to_json).not_to include("private-recording-name", "/private/recordings")
    end

    it "keeps the journey stable while assigning a new run after completion" do
      first_run_id = described_class.start!(
        asset: asset,
        actor_kind: "operator",
        intent_id: "process_media_for_publication",
        trigger: "first_execution"
      )
      PanoramicRun.find(first_run_id).update!(status: "completed", completed_at: Time.current)

      second_run_id = described_class.ensure_run!(asset: asset)

      expect(second_run_id).not_to eq(first_run_id)
      expect(PanoramicRun.find(second_run_id).journey_id).to eq(PanoramicRun.find(first_run_id).journey_id)
    end

    it "preserves the parent journey while assigning a distinct child execution identity" do
      parent_id = described_class.start!(
        asset: asset,
        actor_kind: "operator",
        intent_id: "process_media_for_publication",
        trigger: "test_fixture"
      )
      parent = PanoramicRun.find(parent_id)
      child_id = described_class.start!(
        actor_kind: "subprocess",
        intent_id: "transcribe_media",
        trigger: "canonical_transcription_requested",
        flow_id: "ztranscribe.v1",
        parent_run_id: parent.id,
        parent_checkpoint_id: "transcription.canonical_ingress"
      )
      child = PanoramicRun.find(child_id)

      expect(child.id).not_to eq(parent.id)
      expect(child.journey_id).to eq(parent.journey_id)
      expect(child.parent_run_id).to eq(parent.id)
      expect(child.parent_checkpoint_id).to eq("transcription.canonical_ingress")
      expect(child.correlation_id).not_to eq(parent.correlation_id)
    end
  end

  describe ".measure" do
    it "records entry and exit with bounded output metadata and latency" do
      run_id = described_class.start!(
        asset: asset,
        actor_kind: "operator",
        intent_id: "process_media_for_publication",
        trigger: "test_fixture"
      )

      result = described_class.measure(
        asset: asset,
        run_id: run_id,
        point_id: "transcription.local.ztranscribe",
        stage: "local_transcription",
        component: "ztranscribe",
        details: { "engine" => "ztranscribe", "profile" => "standard" },
        result_details: ->(value) { { "words" => value.fetch(:text).split.size, "characters" => value.fetch(:text).length } }
      ) do
        { text: "a test transcript that stays outside trail evidence", vtt: "WEBVTT" }
      end

      points = asset.media_asset_events.where(event_type: "panoramic_checkpoint").order(:created_at).map { |event| event.details.fetch("pv") }
      expect(result[:vtt]).to eq("WEBVTT")
      expect(points.map { |point| point["outcome"] }).to eq(%w[entry exit])
      expect(points.first["trace_id"]).to match(/\A[0-9a-f]{32}\z/)
      expect(points.first["span_id"]).to match(/\A[0-9a-f]{16}\z/)
      expect(points.last["trace_id"]).to eq(points.first["trace_id"])
      expect(points.last["span_id"]).to eq(points.first["span_id"])
      expect(points.last).to include("words" => 8, "engine" => "ztranscribe")
      expect(points.last).to have_key("duration_ms")
      expect(points.to_json).not_to include("test transcript")
    end

    it "propagates unified run trace_id and W3C traceparent across disconnected job contexts" do
      run_id = described_class.start!(
        asset: asset,
        actor_kind: "operator",
        intent_id: "process_media_for_publication",
        trigger: "test_fixture"
      )
      start_pv = asset.media_asset_events.find_by!(event_type: "panoramic_trail_started").details.fetch("pv")
      origin_trace_id = start_pv.fetch("trace_id")

      # Simulate a separate Solid Queue job running inside its own root span
      other_tracer = OpenTelemetry.tracer_provider.tracer("solid_queue.test")
      captured_env = nil
      other_tracer.in_span("unrelated_job_root") do
        described_class.with_run_span(run_id, "media.enrich_asset") do
          described_class.measure(
            asset: asset,
            run_id: run_id,
            point_id: "transcription.local.ztranscribe",
            stage: "local_transcription",
            component: "ztranscribe"
          ) do
            captured_env = described_class.subprocess_otel_env(run_id: run_id)
            "done"
          end
        end
      end

      points = asset.media_asset_events.where(event_type: "panoramic_checkpoint").order(:created_at).map { |event| event.details.fetch("pv") }
      expect(points.map { |p| p["trace_id"] }.uniq).to eq([origin_trace_id])
      expect(captured_env["ZDOTS_TRACE_ID"]).to eq(origin_trace_id)
      expect(captured_env["ZDOTS_PARENT_SPAN_ID"]).to eq(points.last["span_id"])
      expect(captured_env["TRACEPARENT"]).to eq("00-#{origin_trace_id}-#{points.last['span_id']}-01")
    end

    it "records only the exception class when a checkpoint fails" do
      run_id = described_class.start!(
        asset: asset,
        actor_kind: "operator",
        intent_id: "process_media_for_publication",
        trigger: "test_fixture"
      )

      expect do
        described_class.measure(
          asset: asset,
          run_id: run_id,
          point_id: "transcription.local.ztranscribe",
          stage: "local_transcription",
          component: "ztranscribe"
        ) { raise ArgumentError, "private transcript and source path" }
      end.to raise_error(ArgumentError)

      error_point = asset.media_asset_events.where(event_type: "panoramic_checkpoint").order(:created_at).last.details.fetch("pv")
      expect(error_point).to include("outcome" => "error", "error_type" => "ArgumentError")
      expect(error_point.to_json).not_to include("private transcript", "source path")
    end
  end

  describe ".checkpoint!" do
    it "keeps checkpoint event and normalized observation persistence atomic" do
      run_id = described_class.start!(
        asset: asset,
        actor_kind: "operator",
        intent_id: "process_media_for_publication",
        trigger: "test_fixture"
      )
      event_count = asset.media_asset_events.where(event_type: "panoramic_checkpoint").count
      observation_count = PanoramicObservation.where(panoramic_run_id: run_id).count
      allow(PanoramicObservation).to receive(:create!).and_raise(StandardError, "observation persistence failed")

      expect do
        described_class.checkpoint!(
          asset: asset,
          run_id: run_id,
          point_id: "transcription.local.ztranscribe",
          stage: "local_transcription",
          component: "ztranscribe",
          outcome: "exit"
        )
      end.to raise_error(PanoramicTrailService::EvidencePersistenceError)

      expect(asset.media_asset_events.where(event_type: "panoramic_checkpoint").count).to eq(event_count)
      expect(PanoramicObservation.where(panoramic_run_id: run_id).count).to eq(observation_count)
    end

    it "does not report a started run when ingress evidence cannot be persisted" do
      allow(PanoramicObservation).to receive(:create!).and_raise(StandardError, "observation persistence failed")

      expect do
        described_class.start!(asset: asset, actor_kind: "operator", intent_id: "process_media_for_publication",
          trigger: "test_fixture")
      end.to raise_error(PanoramicTrailService::EvidencePersistenceError)

      expect(asset.media_asset_events.where(event_type: "panoramic_trail_started")).to be_empty
      expect(PanoramicRun.where(media_asset: asset)).to be_empty
    end
  end

  it "records branch counts only on a gate decision marker" do
    run_id = described_class.start!(
      asset: asset,
      actor_kind: "operator",
      intent_id: "process_media_for_publication",
      trigger: "test_fixture"
    )
    described_class.checkpoint!(
      asset: asset,
      run_id: run_id,
      point_id: "enrichment.title_review_gate",
      stage: "enrichment",
      component: "media-pipeline",
      outcome: "review_required"
    )

    decision = asset.media_asset_events.where(event_type: "panoramic_checkpoint").last.details.dig("pv")
    entry = asset.media_asset_events.find_by!(event_type: "panoramic_trail_started").details.dig("pv")
    expect(decision).to include(
      "route_id" => "enrichment.title_review_gate",
      "decision" => "offramp",
      "disposition" => "review_required",
      "eligible_count" => 1,
      "continued_count" => 0,
      "offramp_count" => 1
    )
    expect(entry).not_to have_key("eligible_count")
  end
end
