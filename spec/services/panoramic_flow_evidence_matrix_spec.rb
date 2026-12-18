# frozen_string_literal: true

require "rails_helper"

RSpec.describe PanoramicFlowPillar do
  let(:target) do
    MediaTarget.create!(slug: "matrix-target", series_name: "Matrix Target", playlist_id: "PLMatrix",
      editorial_review_required: false)
  end

  let(:asset) do
    MediaAsset.create!(media_target: target, filename: "matrix.mp4", file_path: "/tmp/matrix.mp4",
      status: :pending, editorial_review_required: false)
  end

  it "distinguishes mapped surfaces with no run from observed zero boundaries" do
    before_sample = described_class.census.dig(:evidence_matrix, :flows)
      .find { |flow| flow[:flow_id] == "intake-scan.v1" }
    expect(before_sample.dig(:boundaries, "ingress", :state)).to eq("mapped_but_unobserved")

    expect do
      PanoramicFlowPillar.with_pillar(surface: "solid_queue", boundary_uri: "solid_queue://media_hydrate/ScanIntakeQueuesJob",
        flow_id: "intake-scan.v1") do
        PanoramicTrailService.start!(asset: asset, actor_kind: "spec", intent_id: "matrix_sample",
          trigger: "spec", flow_id: "media-publication.v3", point_id: "intake.detected",
          boundary_uri: "maildir://matrix-target/pending")
        raise "exercise held egress sample"
      end
    end.to raise_error("exercise held egress sample")

    after_sample = described_class.census.dig(:evidence_matrix, :flows)
      .find { |flow| flow[:flow_id] == "intake-scan.v1" }
    expect(after_sample.dig(:boundaries, "ingress", :state)).to eq("observed")
    expect(after_sample.dig(:boundaries, "egress", :state)).to eq("observed_zero")
    expect(after_sample.dig(:boundaries, "error", :state)).to eq("observed")
    expect(PanoramicBoundaryEvent.where(surface_flow_id: "intake-scan.v1", boundary_role: "error").last.error_type).to eq("RuntimeError")
    expect(after_sample[:runs_without_observations]).to eq(0)
    expect(after_sample[:unclosed_interactions]).to eq(0)
  end

  it "reports unavailable when evidence queries fail" do
    allow(PanoramicBoundaryEvent).to receive(:group).and_raise(ActiveRecord::StatementInvalid, "query failed")

    expect(described_class.census.dig(:evidence_matrix, :state)).to eq("unavailable")
  end

  it "reports discovered entrypoints that have no catalog mapping" do
    allow(described_class).to receive(:discover_application_jobs).and_return(["UnmappedBackgroundJob"])

    census = described_class.census

    expect(census.dig(:coverage, :complete)).to be(false)
    expect(census.dig(:coverage, :unmapped, :jobs)).to include("UnmappedBackgroundJob")
  end

  it "surfaces an ingress whose terminal evidence could not be persisted" do
    allow(PanoramicBoundaryEvent).to receive(:create!).and_wrap_original do |original, **attributes|
      raise ActiveRecord::StatementInvalid, "terminal write failed" if attributes[:boundary_role] == "egress"

      original.call(**attributes)
    end

    expect do
      described_class.with_pillar(surface: "cli", boundary_uri: "cli://mp/scan", flow_id: "intake-scan.v1") { :done }
    end.to raise_error(PanoramicTrailService::EvidencePersistenceError)

    intake = described_class.census.dig(:evidence_matrix, :flows).find { |flow| flow[:flow_id] == "intake-scan.v1" }
    expect(intake[:interactions]).to eq(1)
    expect(intake[:unclosed_interactions]).to eq(1)
    expect(intake[:live_unclosed_interactions]).to eq(1)
    expect(intake[:terminal_unclosed_interactions]).to eq(0)
  end

  it "retains terminal-run orphan boundaries while excluding them from live interaction failures" do
    run_id = PanoramicTrailService.start!(asset: asset, actor_kind: "worker", intent_id: "terminal_sample",
      trigger: "spec", flow_id: "media-publication.v3", point_id: "publication.execute")
    run = PanoramicRun.find(run_id)
    run.update!(status: "failed", completed_at: Time.current)
    pair_id = SecureRandom.uuid
    PanoramicBoundaryEvent.create!(
      event_uuid: SecureRandom.uuid,
      boundary_pair_id: pair_id,
      panoramic_run_id: run.id,
      surface_flow_id: "youtube-publication.v1",
      boundary_role: "ingress",
      surface: "solid_queue",
      boundary_uri: "solid_queue://media_publish/PublishMediaAssetJob",
      trigger: "PublishMediaAssetJob",
      actor_kind: "worker",
      outcome: "entry",
      observed_at: Time.current
    )

    flow = described_class.census.dig(:evidence_matrix, :flows)
      .find { |row| row[:flow_id] == "youtube-publication.v1" }

    expect(flow[:unclosed_interactions]).to eq(1)
    expect(flow[:terminal_unclosed_interactions]).to eq(1)
    expect(flow[:live_unclosed_interactions]).to eq(0)
  end
end
