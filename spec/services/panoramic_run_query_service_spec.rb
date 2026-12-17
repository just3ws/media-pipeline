# frozen_string_literal: true

require "rails_helper"

RSpec.describe PanoramicRunQueryService do
  let(:target) do
    MediaTarget.create!(slug: "panoramic-query", series_name: "Panoramic Query", playlist_id: "PLQuery123")
  end
  let(:asset) do
    MediaAsset.create!(media_target: target, filename: "query-recording.mp4", file_path: "/tmp/query-recording.mp4", status: :pending)
  end

  it "loads asset-backed runs from the canonical run and observation records" do
    run_id = PanoramicTrailService.start!(asset: asset, actor_kind: "operator",
      intent_id: "process_media_for_publication", trigger: "query_spec")
    PanoramicTrailService.checkpoint!(asset: asset, run_id: run_id, point_id: "enrichment.process",
      stage: "enrichment", component: "spec", outcome: "exit")

    result = described_class.fetch(run_id)

    expect(result[:run].id).to eq(run_id)
    expect(result[:start_event].event_type).to eq("panoramic_trail_started")
    expect(result[:asset]).to eq(asset)
    expect(result[:points].map { |point| point["point_id"] }).to include("intake.detected", "enrichment.process")
    expect(described_class.recent.map(&:id)).to include(run_id)
  end

  it "loads standalone subprocess runs without requiring a media event" do
    run_id = PanoramicTrailService.start!(actor_kind: "subprocess", intent_id: "canonical_transcription",
      trigger: "query_spec", flow_id: "ztranscribe.v1", point_id: "transcription.canonical_ingress",
      stage: "ingress", component: "ztranscribe", boundary_uri: "subprocess://ztranscribe/ingress")
    PanoramicTrailService.checkpoint!(run_id: run_id, point_id: "transcription.input_error", stage: "ingress",
      component: "ztranscribe", outcome: "error", boundary_role: "error",
      boundary_uri: "subprocess://ztranscribe/error")

    result = described_class.fetch(run_id)

    expect(result[:start_event]).to be_nil
    expect(result[:asset]).to be_nil
    expect(result[:metadata]).to include("flow_id" => "ztranscribe.v1", "actor_kind" => "subprocess")
    expect(result[:points].map { |point| point["boundary_role"] }).to include("ingress", "error")
    expect(described_class.recent(flow_id: "ztranscribe.v1").map(&:id)).to include(run_id)
  end
end
