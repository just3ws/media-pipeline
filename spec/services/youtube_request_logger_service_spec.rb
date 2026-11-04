# frozen_string_literal: true

require "rails_helper"

RSpec.describe YoutubeRequestLoggerService do
  let(:test_log_file) { Rails.root.join("tmp/test_youtube_requests.jsonl").to_s }

  before do
    allow(PipelineConfigService).to receive(:youtube_request_log).and_return(test_log_file)
    FileUtils.rm_f(test_log_file)
  end

  after do
    FileUtils.rm_f(test_log_file)
  end

  describe ".log_request" do
    it "appends a structured JSON line with timing, quota, and sanitized parameters" do
      entry = described_class.log_request(
        method: "GET",
        url: "https://www.googleapis.com/youtube/v3/videos?part=snippet&id=test1234&key=SECRET_KEY",
        operation: "get_video",
        status_code: 200,
        duration_ms: 145.2,
        quota_cost: 1,
        headers: { "Authorization" => "Bearer secret_access_token", "User-Agent" => "media-pipeline" },
        request_summary: { video_id: "test1234" },
        response_summary: { items_count: 1 }
      )

      expect(entry).to be_a(Hash)
      expect(entry["operation"]).to eq("get_video")
      expect(entry["method"]).to eq("GET")
      expect(entry["status_code"]).to eq(200)
      expect(entry["duration_ms"]).to eq(145.2)
      expect(entry["quota_cost"]).to eq(1)
      expect(entry["endpoint"]).to eq("/youtube/v3/videos")
      expect(entry["headers"]["Authorization"]).to eq("Bearer [REDACTED]")
      expect(entry["params"]["id"]).to eq("test1234")
      expect(entry["params"]).not_to have_key("key")

      expect(File.exist?(test_log_file)).to be true
      lines = File.readlines(test_log_file)
      expect(lines.size).to eq(1)
      parsed = JSON.parse(lines.first)
      expect(parsed["id"]).to eq(entry["id"])
      expect(parsed["operation"]).to eq("get_video")
    end

    it "safely captures errors and records status_code" do
      entry = described_class.log_request(
        method: "POST",
        url: "https://www.googleapis.com/upload/youtube/v3/videos?uploadType=resumable",
        operation: "upload_video_init",
        status_code: 403,
        duration_ms: 85.0,
        quota_cost: 0,
        error: "YouTube upload initiation quota exceeded (HTTP 403)"
      )

      expect(entry["status_code"]).to eq(403)
      expect(entry["error"]).to include("quota exceeded")
    end
  end

  describe ".read_entries and filtering" do
    before do
      described_class.log_request(
        method: "GET",
        url: "https://www.googleapis.com/youtube/v3/videos?id=v1",
        operation: "get_video",
        status_code: 200,
        duration_ms: 50.0,
        quota_cost: 1
      )
      described_class.log_request(
        method: "POST",
        url: "https://www.googleapis.com/youtube/v3/playlistItems",
        operation: "add_playlist_item",
        status_code: 500,
        duration_ms: 120.0,
        quota_cost: 0,
        error: "Internal Server Error"
      )
      described_class.log_request(
        method: "PUT",
        url: "https://upload.youtube.com/chunk",
        operation: "upload_video_chunk",
        status_code: 200,
        duration_ms: 3200.0,
        quota_cost: 1600
      )
    end

    it "reads entries in reverse chronological order" do
      entries = described_class.read_entries(limit: 10)
      expect(entries.size).to eq(3)
      expect(entries.first["operation"]).to eq("upload_video_chunk")
      expect(entries.last["operation"]).to eq("get_video")
    end

    it "filters by operation" do
      entries = described_class.read_entries(operation: "add_playlist_item")
      expect(entries.size).to eq(1)
      expect(entries.first["operation"]).to eq("add_playlist_item")
    end

    it "filters by error_only" do
      entries = described_class.read_entries(error_only: true)
      expect(entries.size).to eq(1)
      expect(entries.first["operation"]).to eq("add_playlist_item")
      expect(entries.first["status_code"]).to eq(500)
    end
  end

  describe ".summary and optimization insights" do
    it "returns clean zero state when log file is absent" do
      FileUtils.rm_f(test_log_file)
      summary = described_class.summary(days: 7)
      expect(summary["total_requests"]).to eq(0)
      expect(summary["total_quota_spent"]).to eq(0)
      expect(summary["optimization_insights"]).to eq([])
    end

    it "computes metrics and detects redundant video queries and quota consumers" do
      now = Time.now.utc
      # 3 calls for the same video ID within 2 minutes to trigger redundant query detection
      3.times do |i|
        described_class.log_request(
          method: "GET",
          url: "https://www.googleapis.com/youtube/v3/videos?part=snippet&id=vid_repeat",
          operation: "get_video",
          params: { "id" => "vid_repeat" },
          status_code: 200,
          duration_ms: 60.0,
          quota_cost: 1
        )
      end

      # High quota operation
      described_class.log_request(
        method: "PUT",
        url: "https://upload.youtube.com/chunk",
        operation: "upload_video_chunk",
        status_code: 200,
        duration_ms: 2200.0,
        quota_cost: 7000
      )

      # 403 error
      described_class.log_request(
        method: "GET",
        url: "https://www.googleapis.com/youtube/v3/channels?mine=true",
        operation: "get_channel_info",
        status_code: 403,
        duration_ms: 70.0,
        quota_cost: 0,
        error: "Quota exceeded"
      )

      summary = described_class.summary(days: 7)

      expect(summary["total_requests"]).to eq(5)
      expect(summary["total_quota_spent"]).to eq(7003)
      expect(summary["success_count"]).to eq(4)
      expect(summary["error_count"]).to eq(1)
      expect(summary["success_rate_percent"]).to eq(80.0)
      expect(summary["by_operation"]["get_video"]["count"]).to eq(3)
      expect(summary["by_operation"]["upload_video_chunk"]["quota"]).to eq(7000)
      expect(summary["by_status_code"]["200"]).to eq(4)
      expect(summary["by_status_code"]["403"]).to eq(1)

      insights = summary["optimization_insights"]
      expect(insights).not_to be_empty
      titles = insights.map { |i| i["title"] }
      expect(titles).to include("Redundant Metadata Reads Detected")
      expect(titles).to include("Quota Exhaustion Events (HTTP 403)")
      expect(titles).to include("Dominant Quota Consumer: upload_video_chunk")
    end
  end

  describe ".clear_log!" do
    it "truncates existing log file to zero bytes" do
      described_class.log_request(
        method: "GET",
        url: "https://www.googleapis.com/youtube/v3/channels?mine=true",
        operation: "get_channel_info",
        status_code: 200,
        duration_ms: 40.0,
        quota_cost: 1
      )
      expect(File.size(test_log_file)).to be > 0

      expect(described_class.clear_log!).to be true
      expect(File.size(test_log_file)).to eq(0)
    end
  end
end
