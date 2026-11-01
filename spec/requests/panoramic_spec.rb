# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Panoramic View", type: :request do
  let(:target) do
    MediaTarget.create!(slug: "ramblin-amblin", series_name: "Ramblin' & Amblin'", playlist_id: "PLTest123")
  end
  let(:asset) do
    MediaAsset.create!(
      media_target: target,
      filename: "tracer-fixture.mp4",
      file_path: "/tmp/tracer-fixture.mp4",
      video_id: "abcDEF12345",
      title: "A known test recording",
      status: :pending
    )
  end
  let(:run_id) do
    PanoramicTrailService.start!(
      asset: asset,
      actor_kind: "filesystem_intake",
      intent_id: "process_media_for_publication",
      trigger: "pending_directory_detected"
    )
  end

  before do
    allow(CanonicalTranscriptionStatusService).to receive(:fetch).and_return({ "state" => "not_found" })
  end

  it "lists persisted trails by recent intake" do
    run_id

    get panoramic_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Panoramic View", "A known test recording", "Open trail")
    expect(response.body).to include(panoramic_run_path(run_id: run_id))
  end

  it "shows component checkpoints in fixed horizontally scrollable lanes" do
    PanoramicTrailService.checkpoint!(
      asset: asset,
      run_id: run_id,
      point_id: "transcription.local.ztranscribe",
      stage: "local_transcription",
      component: "ztranscribe",
      outcome: "exit",
      details: { "engine" => "ztranscribe", "words" => 42 }
    )

    get panoramic_run_path(run_id: run_id)

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Observed system trail", "Transcription local ztranscribe", "No checkpoint observed")
    expect(response.body).to include("flex-wrap: nowrap", "overflow-x: auto", "Canonical transcription")
    expect(response.body).to include("Open canonical ztranscribe entry", "Canonical ztranscribe process", "No canonical source currently matches")
    expect(response.body).not_to include("private transcript")
  end

  it "returns not found for malformed run identities" do
    get panoramic_run_path(run_id: "not-a-run-id")

    expect(response).to have_http_status(:not_found)
  end

  it "exports BPMN derived from the ideal flow and MediaAsset state machine" do
    get panoramic_flow_bpmn_path

    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq("application/xml")
    expect(response.headers["Content-Disposition"]).to include("media-publication.v1.bpmn")
    expect(response.body).to include("MediaAsset AASM lifecycle statechart", "Title review required?", "transcription.local.ztranscribe")
    expect(response.body).to include("statechart_transition_", "finish_hydration")
  end

  it "maps observed branch evidence against expected checkpoints" do
    PanoramicTrailService.checkpoint!(
      asset: asset,
      run_id: run_id,
      point_id: "enrichment.title_review_gate",
      stage: "enrichment",
      component: "media-pipeline",
      outcome: "review_required"
    )

    get panoramic_run_path(run_id: run_id)

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Observed evidence against the ideal flow", "Not reached: publication.quota_gate")
  end

  it "shows canonical transcription progress separately from enqueue evidence" do
    allow(CanonicalTranscriptionStatusService).to receive(:fetch).and_return({
      "state" => "available",
      "source" => { "ingest_status" => "running", "current_stage" => "raw", "in_flight" => true },
      "stages" => [{ "stage" => "raw", "status" => "running", "duration_ms" => nil }]
    })

    get panoramic_run_path(run_id: run_id)

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Canonical ztranscribe process", "Running", "Raw")
    expect(response.body).to include("Latest source-ID match")
    expect(response.body).not_to include("artifact_path", "private transcript")
  end
end
