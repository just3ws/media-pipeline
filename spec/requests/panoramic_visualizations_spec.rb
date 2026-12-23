# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Panoramic View 5-Concept Visualizations", type: :request do
  let(:target) do
    MediaTarget.create!(
      slug: "ramblin-amblin",
      series_name: "Ramblin' & Amblin'",
      playlist_id: "PLTestVis123",
      editorial_review_required: false
    )
  end

  let(:asset) do
    MediaAsset.create!(
      media_target: target,
      filename: "vis-proof-recording.mp4",
      file_path: "/Users/operator/private/vis-proof-recording.mp4",
      video_id: "visProof123",
      title: "Visualization Proof Recording",
      status: :processed,
      editorial_review_required: false
    )
  end

  before do
    allow(CanonicalTranscriptionStatusService).to receive(:fetch).and_return({ "state" => "not_found" })
    allow(ZtranscribeSubsystemHealthService).to receive(:check).and_return({ status: :healthy, summary: "ok", layers: {} })
  end

  def create_five_concept_run_graph!
    parent_run_id = nil

    PanoramicFlowPillar.with_pillar(
      surface: "http",
      boundary_uri: "http://POST/operations/enqueue_staged",
      flow_id: "staging-promotion.v1"
    ) do
      parent_run_id = PanoramicTrailService.start!(
        asset: asset,
        actor_kind: "operator",
        intent_id: "process_media_for_publication",
        trigger: "staged_promoted",
        boundary_uri: "maildir://ramblin-amblin/staged"
      )

      PanoramicTrailService.measure(
        asset: asset,
        run_id: parent_run_id,
        point_id: "transcription.audio.extract",
        stage: "local_transcription",
        component: "ffmpeg",
        ingress_boundary_uri: "maildir://ramblin-amblin/processing"
      ) do
        PanoramicTrailService.record_effector!(boundary_uri: "subprocess://ffmpeg/audio_16k_pcm")
        :extracted
      end

      PanoramicTrailService.checkpoint!(
        asset: asset,
        run_id: parent_run_id,
        point_id: "intake.handoff_to_hydration",
        stage: "intake",
        component: "staging_promotion",
        outcome: "exit",
        boundary_role: "handoff",
        boundary_uri: "solid_queue://media_hydrate/HydrateMediaAssetJob"
      )

      PanoramicTrailService.measure(
        asset: asset,
        run_id: parent_run_id,
        point_id: "transcription.canonical_enqueue",
        stage: "canonical_transcription",
        component: "ztranscribe",
        result_outcome: ->(_res) { "degraded" },
        result_details: ->(_res) { { "component_status" => "failed_exit_1", "disposition" => "subprocess_isolated" } }
      ) do
        PanoramicTrailService.run_subprocess!(
          parent_run_id: parent_run_id,
          parent_checkpoint_id: "transcription.canonical_enqueue",
          asset: asset,
          flow_id: "ztranscribe.v1",
          intent_id: "canonical_knowledge_distillation",
          trigger: "post_publish_canonical_enqueue",
          entry_point_id: "transcription.canonical_ingress",
          entry_stage: "ingress",
          exit_point_id: "canonical_transcription.complete",
          exit_stage: "distillation",
          error_point_id: "transcription.input_error",
          ingress_boundary_uri: "subprocess://ztranscribe/path_b_canonical",
          egress_boundary_uri: "subprocess://ztranscribe/canonical_complete",
          error_boundary_uri: "subprocess://zdots-brain/ingest-media",
          success_predicate: ->(r) { r == :submitted }
        ) { :failed_exit_1 }
      end

      PanoramicTrailService.checkpoint!(
        asset: asset,
        run_id: parent_run_id,
        point_id: "publication.complete",
        stage: "publication",
        component: "media-pipeline",
        outcome: "exit",
        boundary_role: "egress",
        boundary_uri: "youtube://videos.insert/visProof123"
      )
    end

    child_run = PanoramicRun.find_by!(parent_run_id: parent_run_id)
    child_err_obs = child_run.panoramic_observations.find_by!(boundary_role: "error")
    err = RuntimeError.new("Subprocess distillation fault")
    err.set_backtrace(["#{Rails.root}/app/services/panoramic_trail_service.rb:385:in 'run_subprocess!'"])
    PipelineError.record_occurrence!(
      error: err,
      handled: true,
      severity: :error,
      source: "ztranscribe_subprocess",
      trace_meta: { trace_id: child_err_obs.trace_id, span_id: child_err_obs.span_id },
      panoramic: {
        run_id: child_run.id,
        journey_id: child_run.journey_id,
        error_id: child_err_obs.observation_uuid,
        paired_ingress_id: child_err_obs.paired_ingress_id,
        causation_id: child_run.causation_id,
        flow_id: child_run.flow_id,
        point_id: child_err_obs.checkpoint_id,
        stage: child_err_obs.stage,
        boundary_uri: "subprocess://zdots-brain/ingest-media",
        media_asset_id: asset.id
      }
    )
    occurrence = PipelineErrorOccurrence.find_by!(error_uuid: child_err_obs.observation_uuid)

    [PanoramicRun.find(parent_run_id), child_run, occurrence]
  end

  it "renders the Cross-Cutting Flow Pillar, 5 intersection hubs, and live boundary counters on /panoramic" do
    parent_run, _child_run, _occurrence = create_five_concept_run_graph!

    get panoramic_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Cross-Cutting Start / Stop Flow Pillar")
    expect(response.body).to include("18 Discrete Flows", "5 Intersection Hubs", "100% Pillar Coverage")
    expect(response.body).to include("Paired Egress/Error UUIDs: 4")
    expect(response.body).to include("Causal Handoffs:")
    expect(response.body).to include("Child Subprocess Runs: 1")
    expect(response.body).to include("Error Occurrences: 1")
    expect(response.body).to include("Declared process surfaces and observed evidence", "Mapped, no sample",
      "Interactions / unclosed (live, terminal) / runs without observations")
    expect(response.body).to include("Maildir Lifecycle Directories &amp; FileProvider")
    expect(response.body).to include("YouTube Daily Quota Budget (10,000u)")
    expect(response.body).to include(panoramic_orbit_path, panoramic_atlas_path)
    expect(response.body).to include(panoramic_run_path(run_id: parent_run.id))
  end

  it "opens a standalone subprocess run from its normalized observations" do
    run_id = PanoramicTrailService.start!(actor_kind: "subprocess", intent_id: "canonical_transcription",
      trigger: "standalone_request_spec", flow_id: "ztranscribe.v1", point_id: "transcription.canonical_ingress",
      stage: "ingress", component: "ztranscribe", boundary_uri: "subprocess://ztranscribe/ingress")
    PanoramicTrailService.checkpoint!(run_id: run_id, point_id: "transcription.input_error", stage: "ingress",
      component: "ztranscribe", outcome: "error", boundary_role: "error",
      boundary_uri: "subprocess://ztranscribe/error")

    get panoramic_run_path(run_id: run_id)

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Panoramic run #{run_id.first(8)}", "Standalone run", run_id, "ERROR")
    expect(response.body).to include("subprocess://ztranscribe/error")

    get panoramic_run_path(run_id: run_id, format: :json)

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.dig("run", "flow_id")).to eq("ztranscribe.v1")
    expect(response.parsed_body.fetch("observations").map { |point| point["boundary_role"] }).to include("ingress", "error")
  end

  it "renders envelope UUIDs, dual boundary coordinates, causation, isolated child runs, and error occurrences on /panoramic/:run_id" do
    parent_run, child_run, occurrence = create_five_concept_run_graph!

    get panoramic_run_path(run_id: parent_run.id)

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Published, canonical distillation isolated")
    expect(response.body).to include("Ingress UUID &amp; Coordinate", parent_run.ingress_id, "maildir://ramblin-amblin/staged")
    expect(response.body).to include("Settled Egress / Error UUID", parent_run.terminal_observation_id, "youtube://videos.insert/visProof123")
    expect(response.body).to include("Cross-cutting surface ingress, egress, and errors", "http://POST/operations/enqueue_staged")
    expect(response.body).to include("subprocess://ffmpeg/audio_16k_pcm")
    expect(response.body).to include("paired ingress", "causation", "HANDOFF", "EGRESS", "INGRESS")
    expect(response.body).to include("Isolated Subprocess Runs &amp; Settled Error Occurrences")
    expect(response.body).to include(child_run.id, child_run.flow_id, "transcription.canonical_enqueue")
    expect(response.body).to include(child_run.ingress_id, "subprocess://zdots-brain/ingest-media")
    expect(response.body).to include(occurrence.error_uuid)
  end

  it "embeds the Flow Pillar & Hubs tab and all 18 discrete flows in /panoramic/atlas" do
    get panoramic_atlas_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Panoramic View Interactive Atlas")
    expect(response.body).to include("Flow Pillar &amp; Hubs (18 Flows)")
    expect(response.body).to include("panel-pillar", "hub_maildir_queues", "hub_youtube_quota_ledger")
    expect(response.body).to include("staging-promotion.v1", "ztranscribe.v1", "pg://pipeline_error_occurrences")
    expect(response.body).to include('"discrete_flow_count":18', '"intersection_hub_count":5', '"complete":true')
  end

  it "exposes flow pillar, boundary stats, child run steps, and boundary telemetry in /panoramic/orbit and /panoramic/graph.json" do
    parent_run, child_run, _occurrence = create_five_concept_run_graph!

    get panoramic_orbit_path
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("3D Panoramic Orbit", "Live Step Boundary &amp; Telemetry UUIDs")

    get panoramic_graph_path
    expect(response).to have_http_status(:ok)
    payload = JSON.parse(response.body)

    expect(payload.dig("summary", "discrete_flow_count")).to eq(18)
    expect(payload.dig("summary", "intersection_hub_count")).to eq(5)
    expect(payload.dig("summary", "pillar_coverage_complete")).to be(true)
    expect(payload.dig("summary", "observed_boundaries", "subprocess_child_runs_count")).to be >= 1
    expect(payload.dig("summary", "observed_boundaries", "error_occurrences_count")).to be >= 1
    expect(payload.dig("flow_pillar", "discrete_flow_count")).to eq(18)
    expect(payload.dig("flow_pillar", "coverage", "complete")).to be(true)
    expect(payload.dig("flow_pillar", "evidence_matrix", "state")).to eq("available")
    expect(payload.dig("flow_pillar", "evidence_matrix", "flows").size).to eq(18)
    expect(payload.dig("flow_pillar", "intersection_hubs").size).to eq(5)

    journey = payload.fetch("journeys").find { |j| j["id"] == parent_run.id }
    expect(journey).to be_present
    expect(journey["ingress_id"]).to eq(parent_run.ingress_id)
    expect(journey["terminal_observation_id"]).to eq(parent_run.terminal_observation_id)
    expect(journey["ingress_boundary_uri"]).to eq("maildir://ramblin-amblin/staged")
    expect(journey["terminal_boundary_uri"]).to eq("youtube://videos.insert/visProof123")
    expect(journey["evidence_state"]).to eq("success_observed")
    expect(journey["evidence_complete"]).to be(true)
    expect(journey.fetch("surface_boundaries").map { |boundary| boundary["boundary_role"] }).to include("ingress", "egress")
    expect(journey.fetch("surface_boundaries").map { |boundary| boundary["boundary_role"] }).to include("error")
    expect(journey["child_run_ids"]).to include(child_run.id)

    boundary_uris = journey["steps"].filter_map { |s| s["boundary_uri"] }
    expect(boundary_uris).to include("maildir://ramblin-amblin/staged", "subprocess://ffmpeg/audio_16k_pcm", "youtube://videos.insert/visProof123")
  end

  it "sets Access-Control-Allow-Origin strictly for loopback origins on /panoramic/graph.json" do
    get panoramic_graph_path, headers: { "Origin" => "http://localhost:4000" }
    expect(response).to have_http_status(:ok)
    expect(response.headers["Access-Control-Allow-Origin"]).to eq("http://localhost:4000")

    get panoramic_graph_path, headers: { "Origin" => "https://untrusted.example" }
    expect(response).to have_http_status(:ok)
    expect(response.headers["Access-Control-Allow-Origin"]).to be_nil
  end
end
