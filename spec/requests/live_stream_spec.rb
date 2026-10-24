# frozen_string_literal: true

require "rails_helper"

RSpec.describe "LiveStream & Operations", type: :request do
  let!(:target) do
    MediaTarget.create!(
      slug: "ramblin-amblin",
      series_name: "Ramblin' & Amblin'",
      playlist_id: "PLNtb969T2-l0"
    )
  end

  let!(:asset) do
    MediaAsset.create!(
      media_target: target,
      filename: "VID_20261024_01.mp4",
      status: "processed",
      title: "Ramblin' Episode"
    )
  end

  describe "GET /api/status" do
    it "returns HTTP 200 with structured JSON telemetry" do
      get "/api/status"

      expect(response).to have_http_status(:ok)
      json = JSON.parse(response.body)

      expect(json["service"]).to eq("media-pipeline")
      expect(json["port"]).to eq(32000)
      expect(json["host"]).to eq("media-pipeline.localhost")
      expect(json["queues"]).to include(
        "pending" => 0,
        "processing" => 0,
        "blocked" => 0,
        "failed" => 0,
        "processed" => 1
      )
      expect(json["quota"]).to include("in_cooldown" => false)
      expect(json["telemetry"]).to include("endpoint" => "http://127.0.0.1:4318")
      expect(json["targets"].first).to include(
        "slug" => "ramblin-amblin",
        "series_name" => "Ramblin' & Amblin'",
        "playlist_id" => "PLNtb969T2-l0",
        "asset_count" => 1
      )
      expect(json["recent_events"].first).to include(
        "filename" => "VID_20261024_01.mp4",
        "status" => "processed",
        "target" => "ramblin-amblin"
      )
    end
  end

  describe "POST /operations/scan" do
    it "enqueues ScanIntakeQueuesJob and responds to JSON" do
      expect {
        post "/operations/scan", headers: { "Accept" => "application/json" }
      }.to have_enqueued_job(ScanIntakeQueuesJob)

      expect(response).to have_http_status(:ok)
      json = JSON.parse(response.body)
      expect(json["status"]).to eq("enqueued")
    end

    it "redirects to root on HTML request" do
      post "/operations/scan"
      expect(response).to redirect_to(root_path)
      follow_redirect!
      expect(response.body).to include("Queue scan initiated.")
    end
  end

  describe "POST /operations/sync_targets" do
    before do
      allow(TargetSyncService).to receive(:sync).and_return(true)
    end

    it "calls TargetSyncService and responds to JSON" do
      post "/operations/sync_targets", headers: { "Accept" => "application/json" }

      expect(response).to have_http_status(:ok)
      json = JSON.parse(response.body)
      expect(json["status"]).to eq("ok")
      expect(json["count"]).to eq(1)
    end

    it "redirects to root on HTML request" do
      post "/operations/sync_targets"
      expect(response).to redirect_to(root_path)
      follow_redirect!
      expect(response.body).to include("Targets synced from canonical source.")
    end
  end
end
