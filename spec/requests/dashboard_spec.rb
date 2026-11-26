# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Dashboard", type: :request do
  describe "GET /" do
    let!(:target) do
      MediaTarget.create!(
        slug: "the-sound-above",
        series_name: "The Sound Above",
        playlist_id: "PLVcmLmfz2uyA"
      )
    end

    let!(:asset) do
      MediaAsset.create!(
        media_target: target,
        filename: "episode-00.mp4",
        status: "processed",
        sync_state: "in_sync",
        title: "Episode 00: Provenance",
        description: "Foundational provenance review.",
        transcript_text: "[SCENE] Studio Introduction: The Sound Above."
      )
    end

    it "renders the operations dashboard successfully with all 9 operational tabs" do
      get "/"
      expect(response).to have_http_status(:ok)

      # Header and KPI
      expect(response.body).to include("Video queue</h1>")
      expect(response.body).to include("Quota wait")
      expect(response.body).to include("Other hold")
      expect(response.body).to include('id="cockpit-more-tabs"')
      expect(response.body).to include("One video at a time")
      expect(response.body).to include("The Sound Above")

      # All 9 tab panes
      expect(response.body).to include('id="tab-pane-queue"')
      expect(response.body).to include('id="tab-pane-teleprompter"')
      expect(response.body).to include('id="tab-pane-status"')
      expect(response.body).to include('id="tab-pane-datalake"')
      expect(response.body).to include("YouTube Datalake &amp; Publish Strategy")
      expect(response.body).to include('id="tab-pane-audit"')
      expect(response.body).to include('id="tab-pane-live"')
      expect(response.body).to include('id="tab-pane-workshop"')
      expect(response.body).to include('id="tab-pane-analytics"')
      expect(response.body).to include('id="tab-pane-reports"')
      expect(response.body).to include('id="tab-pane-bpmn"')
      expect(response.body).to include('id="tab-pane-architecture"')

      # Key Subsystem Integrations
      expect(response.body).to include('id="bpmn-svg-canvas"')
      expect(response.body).to include('id="teleprompter-viewport"')
      expect(response.body).to include('id="teleprompter-draft-indicator"')
      expect(response.body).to include('id="teleprompter-edit-all-btn"')
      expect(response.body).to include("Copy Rundown")
      expect(response.body).to include("textream://read?text=")
      expect(response.body).to include("Catalog Quality Health Score")
      expect(response.body).to include("Corpus Intelligence Transcript Search")
      expect(response.body).to include("Outbound YouTube Data API v3 Telemetry &amp; Optimization")
      expect(response.body).to include("Total Requests")
      expect(response.body).to include("Quota Spent")
      expect(response.body).to include("Video activity")
      expect(response.body).to include('class="queue-flow-canvas"')
      expect(response.body).to include("repeat(9, minmax(250px, 1fr))")
      expect(response.body).to include('id="col-cards-hydrating"')
      expect(response.body).to include('id="col-cards-enriched"')
      expect(response.body).to include('id="col-cards-publishing"')
      expect(response.body).to include('id="col-cards-blocked"')
      expect(response.body).to include("Configuration-Driven Pipeline Steps")

      # Zero em dash compliance check on rendered response body
      dash_char = "\u2014"
      expect(response.body).not_to include(dash_char)
    end
  end

  describe "GET /api/youtube_requests" do
    it "returns JSON containing summary and recent requests array" do
      YoutubeRequestLoggerService.log_request(
        method: "GET",
        url: "https://www.googleapis.com/youtube/v3/videos?id=req_test",
        operation: "get_video",
        status_code: 200,
        duration_ms: 45.0,
        quota_cost: 1
      )

      get "/api/youtube_requests", params: { limit: 5 }
      expect(response).to have_http_status(:ok)

      json = JSON.parse(response.body)
      expect(json).to have_key("summary")
      expect(json).to have_key("requests")
      expect(json["requests"]).to be_an(Array)
      expect(json["requests"].first["operation"]).to eq("get_video")
      expect(json["summary"]["total_requests"]).to be >= 1
    end
  end

  describe "GET /api/reports" do
    it "returns list of daily activity reports in JSON format" do
      DailyActivityReport.create!(
        report_date: Date.current,
        window_started_at: 24.hours.ago,
        window_ended_at: Time.current,
        status: "nominal",
        published_count: 2,
        quota_spent_units: 2400,
        summary_markdown: "# Activity Report"
      )

      get "/api/reports"
      expect(response).to have_http_status(:ok)
      json = JSON.parse(response.body)
      expect(json).to have_key("reports")
      expect(json["reports"]).to be_an(Array)
      expect(json["reports"].first["published_count"]).to eq(2)
    end
  end

  describe "POST /operations/generate_report" do
    it "triggers report generation and redirects or responds with JSON" do
      post "/operations/generate_report", headers: { "ACCEPT" => "application/json" }
      expect(response).to have_http_status(:ok)
      json = JSON.parse(response.body)
      expect(json["status"]).to eq("generated")
      expect(json["report"]).to be_present
      expect(json["report"]["report_date"]).to eq(Date.current.to_s)
    end
  end
end
