# frozen_string_literal: true

require "rails_helper"

RSpec.describe PanoramicAuditService do
  let(:target) do
    MediaTarget.create!(slug: "studio-workbench", series_name: "Studio Workbench", playlist_id: "PLAuditTest1")
  end

  before do
    allow(PipelineStatusService).to receive(:otel_collector_online?).and_return(true)
    allow(CanonicalTranscriptionStatusService).to receive(:calibration).and_return(
      "state" => "database_direct",
      "run_count" => 1,
      "journey_count" => 1,
      "checkpoints" => []
    )
    allow(PanoramicSequenceSchedulerVerifier).to receive(:audit_configuration).and_return(
      valid: true,
      configured_sequence: ["studio-workbench"],
      database_targets: ["studio-workbench"],
      unconfigured_targets_falling_back: [],
      configured_targets_not_in_db: [],
      errors: []
    )
  end

  it "detects stale running runs and unclosed terminal boundary pairs with recommendations" do
    asset = MediaAsset.create!(media_target: target, filename: "audit-sample.mp4", status: :processed)
    stale_run = PanoramicRun.create!(
      media_asset: asset,
      journey_id: SecureRandom.uuid,
      correlation_id: SecureRandom.uuid,
      workflow_id: "media-publication",
      flow_id: "media-publication.v3",
      contract_version: 3,
      run_class: "operational",
      intent_id: "process_media_for_publication",
      actor_kind: "worker",
      trigger: "publication_job_received",
      status: "running",
      started_at: 3.days.ago
    )
    terminal_run = PanoramicRun.create!(
      media_asset: asset,
      journey_id: SecureRandom.uuid,
      correlation_id: SecureRandom.uuid,
      workflow_id: "media-publication",
      flow_id: "media-publication.v3",
      contract_version: 3,
      run_class: "operational",
      intent_id: "process_media_for_publication",
      actor_kind: "worker",
      trigger: "publication_job_received",
      status: "completed",
      started_at: 2.hours.ago,
      completed_at: 1.hour.ago
    )
    PanoramicBoundaryEvent.create!(
      panoramic_run: terminal_run,
      event_uuid: SecureRandom.uuid,
      boundary_pair_id: SecureRandom.uuid,
      boundary_role: "ingress",
      surface_flow_id: "youtube-publication.v1",
      surface: "solid_queue",
      boundary_uri: "solid_queue://media_publish/PublishMediaAssetJob",
      trigger: "job_perform",
      actor_kind: "worker",
      outcome: "entry",
      observed_at: 2.hours.ago
    )

    report = described_class.report(since: 7.days.ago)

    expect(report[:status]).to eq("advisory")
    expect(report.dig(:summary, :stale_running_runs)).to eq(1)
    expect(report.dig(:summary, :open_boundary_pairs)).to eq(1)
    codes = report[:insights].map { |item| item[:code] }
    expect(codes).to include("stale_running_runs", "unclosed_boundary_pairs")
    expect(stale_run.status).to eq("running")
  end

  it "surfaces downstream canonical calibration unavailability and blocked holds" do
    allow(CanonicalTranscriptionStatusService).to receive(:calibration).and_return("state" => "unavailable")
    MediaAsset.create!(media_target: target, filename: "blocked-sample.mp4", title: "Needs Review", status: :blocked)

    report = described_class.report(since: 7.days.ago)
    codes = report[:insights].map { |item| item[:code] }

    expect(report[:status]).to eq("advisory")
    expect(codes).to include("canonical_telemetry_unavailable", "blocked_review_holds")
  end
end
