# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Operations", type: :request do
  let(:target) do
    MediaTarget.create!(
      slug: "ops-series",
      series_name: "Ops Series",
      playlist_id: "PLOps123"
    )
  end

  let!(:failed_asset) do
    MediaAsset.create!(
      media_target: target,
      filename: "failed_take.mp4",
      status: "failed",
      error_message: "Network timeout during upload",
      error_context: "app/jobs/process_media_asset_job.rb:45:in perform"
    )
  end

  let!(:second_failed_asset) do
    MediaAsset.create!(
      media_target: target,
      filename: "failed_take_2.mp4",
      status: "failed",
      error_message: "Corrupt frame at offset 1024"
    )
  end

  describe "POST /operations/requeue/:id" do
    it "requeues a failed asset back to pending status" do
      post "/operations/requeue/#{failed_asset.id}", headers: { "ACCEPT" => "application/json" }
      expect(response).to have_http_status(:ok)
      json = JSON.parse(response.body)
      expect(json["status"]).to eq("requeued")
      expect(json["id"]).to eq(failed_asset.id)

      failed_asset.reload
      expect(failed_asset.status).to eq("pending")
      expect(failed_asset.error_message).to be_nil
      expect(failed_asset.error_context).to be_nil
    end
  end

  describe "POST /operations/requeue_all_failed" do
    it "requeues all quarantined failed assets to pending status" do
      post "/operations/requeue_all_failed", headers: { "ACCEPT" => "application/json" }
      expect(response).to have_http_status(:ok)
      json = JSON.parse(response.body)
      expect(json["status"]).to eq("requeued_all")
      expect(json["count"]).to eq(2)

      expect(MediaAsset.where(status: :failed).count).to eq(0)
      expect(MediaAsset.where(status: :pending).count).to be >= 2
    end
  end

  describe "GET /operations/asset_report/:id" do
    it "returns detailed forensic metadata for an asset" do
      failed_asset.record_event!("test_failure", from_status: "processing", to_status: "failed", details: { reason: "timeout" })

      get "/operations/asset_report/#{failed_asset.id}"
      expect(response).to have_http_status(:ok)
      json = JSON.parse(response.body)
      expect(json["id"]).to eq(failed_asset.id)
      expect(json["filename"]).to eq("failed_take.mp4")
      expect(json["error_message"]).to eq("Network timeout during upload")
      expect(json["summary_badges"]).to be_an(Array)
      expect(json["events"]).to be_an(Array)
      expect(json["events"].last["event_type"]).to eq("test_failure")
    end
  end

  describe "POST /operations/scan" do
    it "schedules queue scan and responds with enqueued status" do
      post "/operations/scan", headers: { "ACCEPT" => "application/json" }
      expect(response).to have_http_status(:ok)
      json = JSON.parse(response.body)
      expect(json["status"]).to eq("enqueued")
    end
  end

  describe "POST /operations/pause and /operations/resume" do
    it "pauses and resumes the media_processing queue" do
      post "/operations/pause", headers: { "ACCEPT" => "application/json" }
      expect(response).to have_http_status(:ok)
      json = JSON.parse(response.body)
      expect(json["status"]).to eq("paused")

      post "/operations/resume", headers: { "ACCEPT" => "application/json" }
      expect(response).to have_http_status(:ok)
      json = JSON.parse(response.body)
      expect(json["status"]).to eq("resumed")
    end
  end

  describe "POST /operations/enqueue_staged" do
    it "promotes a staged file to pending" do
      allow(StagingPromotionService).to receive(:promote).and_return({
        status: "enqueued",
        filename: "VID_20261026_121418509.mp4",
        target_slug: "ops-series"
      })

      post "/operations/enqueue_staged",
           params: { filename: "VID_20261026_121418509.mp4", target_slug: "ops-series" },
           headers: { "ACCEPT" => "application/json" }

      expect(response).to have_http_status(:ok)
      json = JSON.parse(response.body)
      expect(json["status"]).to eq("enqueued")
      expect(json["filename"]).to eq("VID_20261026_121418509.mp4")
    end
  end

  describe "POST /operations/enqueue_all_staged" do
    it "promotes all staged files to pending" do
      allow(StagingPromotionService).to receive(:promote_all).and_return({
        total: 2,
        promoted_count: 2,
        promoted: []
      })

      post "/operations/enqueue_all_staged", headers: { "ACCEPT" => "application/json" }

      expect(response).to have_http_status(:ok)
      json = JSON.parse(response.body)
      expect(json["promoted_count"]).to eq(2)
    end
  end

  describe "GET /operations/staged_report" do
    it "returns inspected context for staged file" do
      allow(StagingPromotionService).to receive(:inspect_file).and_return({
        filename: "VID_20261026_121418509.mp4",
        target_slug: "ops-series",
        file_size_formatted: "150.0 MB",
        recorded_date_formatted: "October 26, 2026"
      })

      get "/operations/staged_report", params: { filename: "VID_20261026_121418509.mp4" }

      expect(response).to have_http_status(:ok)
      json = JSON.parse(response.body)
      expect(json["filename"]).to eq("VID_20261026_121418509.mp4")
      expect(json["recorded_date_formatted"]).to eq("October 26, 2026")
    end
  end
end
