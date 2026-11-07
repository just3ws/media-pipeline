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

    it "does not read staged companion content during status polling" do
      staged_root = Rails.root.join("tmp", "status-staging-#{SecureRandom.hex(4)}")
      staged_dir = staged_root.join(target.slug, "staged")
      FileUtils.mkdir_p(staged_dir)
      staged_file = staged_dir.join("VID_20261026_121418509.mp4")
      FileUtils.touch(staged_file)
      File.write(staged_dir.join("VID_20261026_121418509.txt"), "synthetic private note")

      allow(PipelineConfigService).to receive(:local_base).and_return(staged_root.to_s)
      allow(PipelineConfigService).to receive(:cloud_base).and_return(nil)
      expect(StagingPromotionService).not_to receive(:load_companion_context)

      get "/api/status"

      expect(response).to have_http_status(:ok)
      staged_card = JSON.parse(response.body).dig("queue_items", "staged").find do |item|
        item["filename"] == staged_file.basename.to_s
      end
      expect(staged_card).to be_present
      expect(staged_card).not_to have_key("companion_notes")
    ensure
      FileUtils.remove_entry(staged_root) if staged_root&.exist?
    end

    it "reports lifecycle states in distinct swimlanes with matching counts" do
      enriched = MediaAsset.create!(
        media_target: target,
        filename: "ready.mp4",
        status: :enriched,
        title: "Ready",
        description: "Ready to publish",
        transcript_text: "Transcript",
        transcript_vtt: "WEBVTT\n"
      )
      publishing = MediaAsset.create!(media_target: target, filename: "uploading.mp4", status: :publishing)
      uploaded = MediaAsset.create!(
        media_target: target,
        filename: "uploaded.mp4",
        status: :uploaded,
        video_id: "yt_uploaded_fixture",
        transcript_vtt: "WEBVTT\n"
      )
      blocked = MediaAsset.create!(media_target: target, filename: "held.mp4", status: :blocked, error_message: "Quota hold")
      failed = MediaAsset.create!(
        media_target: target,
        filename: "failed-upload.mp4",
        status: :failed,
        title: "Failed upload",
        description: "Upload failed",
        transcript_text: "Transcript",
        transcript_vtt: "WEBVTT\n",
        error_message: "Resource deadlock avoided - read"
      )
      failed.record_event!("failed", details: { "lane" => "publish" })

      get "/api/status"

      expect(response).to have_http_status(:ok)
      json = JSON.parse(response.body)
      expect(json["queues"]).to include("enriched" => 1, "publishing" => 2, "blocked" => 1, "failed" => 1)
      expect(json.dig("queue_items", "enriched").map { |item| item["id"] }).to eq([enriched.id])
      expect(json.dig("queue_items", "publishing").map { |item| item["id"] }).to match_array([publishing.id, uploaded.id])
      expect(json.dig("queue_items", "blocked").map { |item| item["id"] }).to eq([blocked.id])
      expect(json.dig("queue_items", "failed").first.dig("summary_badges").find { |badge| badge["key"] == "youtube" }["status"]).to eq("failed")
      expect(json.dig("queue_items", "publishing").find { |item| item["id"] == uploaded.id }.dig("summary_badges").find { |badge| badge["key"] == "captions" }["status"]).to eq("pending")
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
