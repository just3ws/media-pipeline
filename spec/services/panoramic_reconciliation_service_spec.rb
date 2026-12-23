# frozen_string_literal: true

require "rails_helper"

RSpec.describe PanoramicReconciliationService do
  let(:target) do
    MediaTarget.create!(slug: "studio-workbench", series_name: "Studio Workbench", playlist_id: "PLReconcile1")
  end
  let(:asset) do
    MediaAsset.create!(media_target: target, filename: "reconcile-sample.mp4", status: :processed)
  end

  it "previews orphaned running runs and terminal unclosed pairs in dry-run without mutating" do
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
      started_at: 2.days.ago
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
      started_at: 3.hours.ago,
      completed_at: 2.hours.ago
    )
    pair_id = SecureRandom.uuid
    PanoramicBoundaryEvent.create!(
      panoramic_run: terminal_run,
      event_uuid: SecureRandom.uuid,
      boundary_pair_id: pair_id,
      boundary_role: "ingress",
      surface_flow_id: "youtube-publication.v1",
      surface: "solid_queue",
      boundary_uri: "solid_queue://media_publish/PublishMediaAssetJob",
      trigger: "job_perform",
      actor_kind: "worker",
      outcome: "entry",
      observed_at: 3.hours.ago
    )

    preview = described_class.reconcile(apply: false)

    expect(preview[:mode]).to eq("dry_run")
    expect(preview[:stale_running_runs_count]).to eq(1)
    expect(preview[:unclosed_terminal_pairs_count]).to eq(1)
    expect(stale_run.reload.status).to eq("running")
    expect(PanoramicBoundaryEvent.where(boundary_pair_id: pair_id).count).to eq(1)

    applied = described_class.reconcile(apply: true)

    expect(applied[:mode]).to eq("applied")
    expect(stale_run.reload.status).to eq("interrupted")
    expect(stale_run.completed_at).to be_present
    pair_roles = PanoramicBoundaryEvent.where(boundary_pair_id: pair_id).order(:observed_at).pluck(:boundary_role, :error_type)
    expect(pair_roles).to eq([["ingress", nil], ["error", "dead_man_timeout"]])
  end
end
