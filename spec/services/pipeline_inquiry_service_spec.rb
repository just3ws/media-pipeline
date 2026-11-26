# frozen_string_literal: true

require "rails_helper"

RSpec.describe PipelineInquiryService do
  let!(:target) do
    MediaTarget.create!(
      slug: "inquiry-test-series",
      series_name: "Inquiry Test Series",
      channel_handle: "@just3ws-mike",
      playlist_id: "PL_INQUIRY_TEST",
      default_privacy: "public",
      ephemerality_enabled: false
    )
  end

  let!(:published_asset) do
    MediaAsset.create!(
      media_target: target,
      filename: "2026-11-26-demo.mp4",
      title: "Systems Craftsmanship Walkthrough",
      description: "Deep dive on queue architecture and YouTube quota handling.",
      status: "processed",
      video_id: "vid12345678",
      youtube_playlist_id: "PL_INQUIRY_TEST",
      privacy: "public",
      duration_seconds: 185,
      transcript_text: "Welcome to the systems craftsmanship walkthrough covering YouTube quota and FIFO queues.",
      transcript_vtt: "WEBVTT\n\n00:00:00.000 --> 00:00:05.000\nWelcome to the systems craftsmanship walkthrough."
    )
  end

  let!(:blocked_asset) do
    MediaAsset.create!(
      media_target: target,
      filename: "2026-11-26-hold.mp4",
      title: "Pending Editorial Review Clip",
      status: "blocked",
      error_message: "Editorial review required before publication."
    )
  end

  describe ".videos" do
    it "filters by status, target, published state, and query" do
      result = described_class.videos(target: "inquiry-test-series", published: true, query: "craftsmanship")
      expect(result[:total_matched]).to eq(1)
      expect(result[:videos].first[:video_id]).to eq("vid12345678")
      expect(result[:videos].first[:youtube_url]).to eq("https://youtu.be/vid12345678")

      blocked = described_class.videos(target: "inquiry-test-series", status: "blocked")
      expect(blocked[:total_matched]).to eq(1)
      expect(blocked[:videos].first[:id]).to eq(blocked_asset.id)
    end

    it "derives episode_key and deduplicates to newest matching asset with latest_per_episode: true" do
      older = MediaAsset.create!(
        media_target: target,
        filename: "ep-01-welcome-and-objective.mp4",
        title: "Old Ep 1",
        status: "processed",
        video_id: "oldEp01Vid1",
        updated_at: 2.days.ago
      )
      newer = MediaAsset.create!(
        media_target: target,
        filename: "ep-01-welcome-and-objective-guide-20261126.mp4",
        title: "New Ep 1",
        status: "processed",
        video_id: "newEp01Vid2",
        updated_at: 1.hour.ago
      )

      all_ep1 = described_class.videos(target: "inquiry-test-series", query: "ep-01-welcome")
      expect(all_ep1[:total_matched]).to eq(2)
      expect(all_ep1[:videos].map { |v| v[:episode_key] }.uniq).to eq(["ep-01-welcome-and-objective"])

      latest = described_class.videos(target: "inquiry-test-series", query: "ep-01-welcome", latest_per_episode: true)
      expect(latest[:total_matched]).to eq(1)
      expect(latest[:videos].first[:id]).to eq(newer.id)
      expect(latest[:videos].first[:video_id]).to eq("newEp01Vid2")
      expect(latest[:videos].first[:episode_key]).to eq("ep-01-welcome-and-objective")
      expect(older.id).not_to eq(newer.id)
    end
  end

  describe ".video" do
    it "resolves by numeric id, YouTube video_id, or filename and includes guards and transcript stats" do
      by_id = described_class.video(published_asset.id)
      by_video_id = described_class.video("vid12345678", include_transcript: true)
      by_filename = described_class.video("2026-11-26-demo.mp4")

      expect(by_id[:id]).to eq(published_asset.id)
      expect(by_video_id[:id]).to eq(published_asset.id)
      expect(by_filename[:id]).to eq(published_asset.id)
      expect(by_video_id.dig(:transcript, :full_text)).to include("FIFO queues")
      expect(by_id.dig(:target, :slug)).to eq("inquiry-test-series")
      expect(by_id[:publication_guards]).to include(:blocking_count, :blocking_guards)
    end

    it "returns nil when asset is not found" do
      expect(described_class.video("nonexistent-video-id")).to be_nil
    end
  end

  describe ".search_transcripts" do
    it "falls back to transcript substring matching when hybrid search returns no chunk results" do
      allow(MediaSearchService).to receive(:search).and_return([])

      result = described_class.search_transcripts("FIFO queues", target: "inquiry-test-series")
      expect(result[:mode]).to eq("transcript_substring_fallback")
      expect(result[:count]).to eq(1)
      expect(result[:results].first[:asset_id]).to eq(published_asset.id)
      expect(result[:results].first[:youtube_url]).to eq("https://youtu.be/vid12345678")
    end
  end

  describe ".youtube" do
    it "returns quota state, video counts, playlists, and telemetry summary" do
      result = described_class.youtube(days: 7, requests_limit: 5)
      expect(result[:quota]).to include(:daily_budget, :spent_today, :remaining_units, :quota_exhausted, :next_reset_at)
      expect(result[:video_counts][:published_with_video_id]).to be >= 1
      expect(result[:playlists].map { |p| p[:slug] }).to include("inquiry-test-series")
      expect(result[:telemetry_summary]).to include("total_requests", "days")
    end
  end

  describe ".targets" do
    it "returns target metadata and per-status asset counts" do
      result = described_class.targets(slug: "inquiry-test-series")
      expect(result[:count]).to eq(1)
      item = result[:targets].first
      expect(item[:total_assets]).to eq(2)
      expect(item[:assets_by_status]).to include("processed" => 1, "blocked" => 1)
    end
  end

  describe ".capabilities and context docs" do
    it "exposes tenets, CLI commands, MCP tools, resources, and allowlisted context docs" do
      caps = described_class.capabilities
      expect(caps[:schema_version]).to eq("1.0.0")
      expect(caps[:service]).to eq("media-pipeline")
      expect(caps.dig(:discovery, :cli, :capabilities)).to eq("bin/mp-capabilities")
      expect(caps.dig(:discovery, :http, :well_known)).to include("/.well-known/media-pipeline-capabilities.json")
      expect(caps[:tenets]).not_to be_empty
      expect(caps[:cli_commands].map { |c| c[:command] }).to include("mp capabilities", "mp inquire", "mp mcp")
      expect(caps[:mcp_tools].map { |t| t[:name] }).to include("media_pipeline_youtube_inquiry", "media_pipeline_capabilities")
      expect(caps[:mcp_prompts].map { |p| p[:name] }).to include("pipeline_health_briefing")
      expect(caps[:context_docs].map { |d| d[:key] }).to include("purpose-specification", "readme")

      doc = described_class.read_context_doc("purpose-specification", max_chars: 1_000)
      expect(doc).not_to be_nil
      expect(doc[:relative_path]).to eq("docs/purpose-specification.md")
      expect(doc[:content]).to include("Media Pipeline System")

      expect(described_class.read_context_doc("../../etc/passwd")).to be_nil
    end
  end
end
