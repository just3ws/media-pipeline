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
    expect(response.body).to include("Panoramic View", "Pipeline Monitoring &amp; Audit Insights", "7-Day Temporal Activity &amp; Code-Change Timeline", "A known test recording", "Open trail", "Lifecycle invariants", "Publishing moves the original Drive master")
    expect(response.body).to include(panoramic_run_path(run_id: run_id))
  end

  it "compares temporal presets and serves window comparison JSON" do
    get panoramic_compare_path, params: { preset: "24h" }

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Temporal Window &amp; Code-Change Diff", "Window KPI Deltas")

    get panoramic_compare_windows_path, params: { preset: "24h" }

    expect(response).to have_http_status(:ok)
    payload = JSON.parse(response.body)
    expect(payload).to include("baseline", "candidate", "deltas", "checkpoints", "code_changes")
  end

  it "serves structured panoramic audit insights JSON" do
    get panoramic_audit_path

    expect(response).to have_http_status(:ok)
    payload = JSON.parse(response.body)
    expect(payload).to include("status", "summary", "insights")
    expect(payload["summary"]).to include("open_boundary_pairs", "stale_running_runs", "slo_policy_count")
  end

  it "compares two executions within the same journey" do
    baseline = run_id
    candidate = PanoramicTrailService.start!(
      asset: asset,
      actor_kind: "filesystem_intake",
      intent_id: "process_media_for_publication",
      trigger: "repeat_execution"
    )
    [baseline, candidate].each_with_index do |id, index|
      PanoramicTrailService.checkpoint!(
        asset: asset, run_id: id, point_id: "transcription.local.ztranscribe",
        stage: "local_transcription", component: "ztranscribe", outcome: "exit",
        duration_ms: 120.0 + index * 10
      )
    end
    allow(CanonicalTranscriptionStatusService).to receive(:fetch).and_return({
      "state" => "available",
      "stages" => [{ "id" => "stage-evidence-1", "stage" => "cleaned", "status" => "done",
        "duration_ms" => 275, "panoramic_run_id" => baseline }]
    })

    get panoramic_compare_path, params: { baseline_run_id: baseline, candidate_run_id: candidate }

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Compare Panoramic runs", "transcription.local.ztranscribe", "canonical_transcription.cleaned", baseline, candidate)
    expect(PanoramicRun.find(baseline).journey_id).to eq(PanoramicRun.find(candidate).journey_id)
  end

  it "maps checkpoints left to right and emitting components top to bottom" do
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
    expect(response.body).to include("Observed system trail", "Transcription local ztranscribe", "No evidence")
    expect(response.body).to include("Emitting component", "horizontally through checkpoints", "Canonical ztranscribe process")
    expect(response.body).to include("panoramic-matrix", "panoramic-event-")
    expect(response.body).to include("panoramic-waterfall-svg", "panoramic-nest-svg")
    expect(response.body).to include("Execution Latency &amp; Handoff Waterfall")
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
    expect(response.headers["Content-Disposition"]).to include("media-publication.v3.bpmn")
    expect(response.body).to include("MediaAsset AASM lifecycle statechart", "Title review required?", "transcription.local.ztranscribe")
    expect(response.body).to include("statechart_transition_", "finish_hydration")
  end

  it "renders the visual BPMN 2.0 workflow diagram page" do
    get panoramic_diagram_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("BPMN 2.0 Architectural Workflow", "bpmn-svg-canvas", "Round-robin priority ring candidate ready?")
    expect(response.body).to include("node-round_robin_gate", "publication.round_robin_gate")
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

  it "shows cancellation and interruption as their own terminal run outcomes" do
    canceled = MediaAsset.create!(media_target: target, filename: "canceled.mp4", status: :pending)
    canceled.cancel_by_operator!
    canceled_run = PanoramicRun.where(media_asset: canceled, status: "canceled").order(:started_at).last

    get panoramic_run_path(run_id: canceled_run.id)

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Canceled by operator")

    interrupted = MediaAsset.create!(media_target: target, filename: "interrupted.mp4", status: :processing)
    interrupted_run_id = PanoramicTrailService.start!(asset: interrupted, actor_kind: "worker", intent_id: "process_media_for_publication", trigger: "worker_interrupted")
    PanoramicTrailService.checkpoint!(asset: interrupted, run_id: interrupted_run_id,
      point_id: "lifecycle.worker_interrupt", stage: "intake", component: "worker", outcome: "interrupted")

    get panoramic_run_path(run_id: interrupted_run_id)

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Interrupted; recoverable")
  end

  it "compares explicit flow contract versions and labels absent evidence" do
    baseline = PanoramicTrailService.start!(asset: asset, actor_kind: "operator", intent_id: "version_check", trigger: "baseline", flow_id: "media-publication.v1")
    candidate = PanoramicTrailService.start!(asset: asset, actor_kind: "operator", intent_id: "version_check", trigger: "candidate", flow_id: "media-publication.v2")

    get panoramic_compare_path, params: { baseline_run_id: baseline, candidate_run_id: candidate }

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("cross-version", "media-publication.v1 contract v1", "media-publication.v2 contract v2", "Not observed in baseline")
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

  it "keeps an earlier failed checkpoint visible in the run status after recovery" do
    asset.update!(status: :processed)
    PanoramicTrailService.checkpoint!(
      asset: asset,
      run_id: run_id,
      point_id: "transcription.canonical_enqueue",
      stage: "canonical_transcription",
      component: "ztranscribe",
      outcome: "error",
      details: { "component_status" => "failed" }
    )
    PanoramicTrailService.checkpoint!(
      asset: asset,
      run_id: run_id,
      point_id: "transcription.canonical_enqueue",
      stage: "canonical_transcription",
      component: "zdots-ingest-media",
      outcome: "exit",
      details: { "component_status" => "operator_retry_submitted" }
    )

    get panoramic_run_path(run_id: run_id)

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Published after operator recovery", "failed", "operator_retry_submitted")
  end

  it "renders authoritative BPMN diagram with gate decisions on panoramic diagram path" do
    get panoramic_diagram_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("BPMN 2.0 Architectural Workflow")
    expect(response.body).to include("node-round_robin_gate")
    expect(response.body).to include("node-round_robin_noop")
    expect(response.body).to include("node-quota_gate")
    expect(response.body).to include("node-title_review")
    expect(response.body).to include("node-content_identity")
    expect(response.body).to include("Gate Decisions Matrix")
    expect(response.body).to include("entry: round_robin_gate")
    expect(response.body).to include("exit: candidate selected in intra-playlist FIFO order")
    expect(response.body).to include("error: no candidate in target queue (noop recorded)")
  end

  it "renders authoritative ztranscribe subprocess BPMN diagram with dual ingress and domain boundaries" do
    get panoramic_ztranscribe_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("ztranscribe Pipeline")
    expect(response.body).to include("Transcription &amp; knowledge subprocess")
    expect(response.body).to include(panoramic_flow_bpmn_path(flow_id: "ztranscribe.v1"))
    expect(response.body).to include("Operational calibration")
    expect(response.body).to include("ztranscribe Subprocess")
    expect(response.body).to include("Media Intake &amp; Publication (Parent Workflow)")
    expect(response.body).to include("Explicit Domain Boundaries: ztranscribe Subprocess Dependency Stack")
    expect(response.body).to include("node-start_fast_wav")
    expect(response.body).to include("node-start_canonical_url")
    expect(response.body).to include("node-input_routing_gate")
    expect(response.body).to include("node-raw")
    expect(response.body).to include("node-exit_fast_stt")
    expect(response.body).to include("node-cleaned")
    expect(response.body).to include("node-boundaries")
    expect(response.body).to include("node-distilled")
    expect(response.body).to include("node-timeline")
    expect(response.body).to include("node-embedded")
    expect(response.body).to include("node-end_canonical")
    expect(response.body).to include("Apple Silicon Metal GPU")
    expect(response.body).to include("whisper-cli")

    get panoramic_flow_bpmn_path(flow_id: "ztranscribe.v1")
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("ztranscribe_lifecycle_statechart")
  end

  it "links to ztranscribe pipeline from media-pipeline navigation and panoramic index" do
    get panoramic_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include('href="/ztranscribe"')
    expect(response.body).to include('href="/panoramic/ztranscribe"')
    expect(response.body).to include("ztranscribe Pipeline")
  end
end
