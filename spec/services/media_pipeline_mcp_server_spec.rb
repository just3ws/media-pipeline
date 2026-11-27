# frozen_string_literal: true

require "rails_helper"

RSpec.describe MediaPipelineMcpServer do
  subject(:server) { described_class.new }

  let!(:target) do
    MediaTarget.create!(
      slug: "mcp-test-series",
      series_name: "MCP Test Series",
      channel_handle: "@just3ws-mike",
      playlist_id: "PL_MCP_TEST",
      default_privacy: "public"
    )
  end

  let!(:asset) do
    MediaAsset.create!(
      media_target: target,
      filename: "mcp-video.mp4",
      title: "MCP Inquiry Test Video",
      status: "processed",
      video_id: "mcpVid99999",
      transcript_text: "Discussing MCP tooling and YouTube pipeline observability."
    )
  end

  describe "protocol handshake and lifecycle" do
    it "responds to initialize with tools, resources, and prompts capabilities" do
      res = server.handle_request({ "jsonrpc" => "2.0", "id" => 1, "method" => "initialize", "params" => {} })
      expect(res[:result][:protocolVersion]).to eq(described_class::PROTOCOL_VERSION)
      expect(res[:result][:capabilities]).to include(:tools, :resources, :prompts)
      expect(res[:result][:serverInfo][:name]).to eq("media-pipeline-mcp")
    end

    it "ignores JSON-RPC notifications without returning a response" do
      expect(server.handle_request({ "jsonrpc" => "2.0", "method" => "notifications/initialized" })).to be_nil
    end

    it "responds to ping" do
      res = server.handle_request({ "jsonrpc" => "2.0", "id" => 2, "method" => "ping" })
      expect(res[:result]).to eq({})
    end

    it "responds to server/discover with tools, resources, and prompts" do
      res = server.handle_request({ "jsonrpc" => "2.0", "id" => 20, "method" => "server/discover" })
      expect(res[:error]).to be_nil
      expect(res[:result][:serverInfo][:name]).to eq("media-pipeline-mcp")
      expect(res[:result][:tools]).not_to be_empty
      expect(res[:result][:resources]).not_to be_empty
      expect(res[:result][:prompts]).not_to be_empty
    end
  end

  describe "tools/list and tools/call" do
    it "lists all pipeline inquiry and operational tools" do
      res = server.handle_request({ "jsonrpc" => "2.0", "id" => 3, "method" => "tools/list" })
      tool_names = res[:result][:tools].map { |t| t[:name] }
      expect(tool_names).to include(
        "media_pipeline_status",
        "media_pipeline_list_assets",
        "media_pipeline_inspect_asset",
        "media_pipeline_search_transcripts",
        "media_pipeline_youtube_inquiry",
        "media_pipeline_datalake",
        "media_pipeline_drift",
        "media_pipeline_publish_plan",
        "media_pipeline_blockages",
        "media_pipeline_targets",
        "media_pipeline_reports",
        "media_pipeline_health",
        "media_pipeline_capabilities",
        "media_pipeline_read_context_doc"
      )
    end

    it "executes video list, inspect, youtube inquiry, capabilities, and context doc tools" do
      list_res = server.handle_request({
        "jsonrpc" => "2.0",
        "id" => 4,
        "method" => "tools/call",
        "params" => {
          "name" => "media_pipeline_list_assets",
          "arguments" => { "target" => "mcp-test-series", "query" => "MCP Inquiry" }
        }
      })
      list_payload = JSON.parse(list_res[:result][:content].first[:text])
      expect(list_payload["total_matched"]).to eq(1)
      expect(list_payload["videos"].first["video_id"]).to eq("mcpVid99999")

      inspect_res = server.handle_request({
        "jsonrpc" => "2.0",
        "id" => 5,
        "method" => "tools/call",
        "params" => {
          "name" => "media_pipeline_inspect_asset",
          "arguments" => { "identifier" => "mcpVid99999" }
        }
      })
      inspect_payload = JSON.parse(inspect_res[:result][:content].first[:text])
      expect(inspect_payload["id"]).to eq(asset.id)
      expect(inspect_payload["youtube_url"]).to eq("https://youtu.be/mcpVid99999")

      yt_res = server.handle_request({
        "jsonrpc" => "2.0",
        "id" => 6,
        "method" => "tools/call",
        "params" => { "name" => "media_pipeline_youtube_inquiry", "arguments" => { "days" => 3 } }
      })
      yt_payload = JSON.parse(yt_res[:result][:content].first[:text])
      expect(yt_payload["quota"]).to include("daily_budget", "remaining_units")

      caps_res = server.handle_request({
        "jsonrpc" => "2.0",
        "id" => 7,
        "method" => "tools/call",
        "params" => { "name" => "media_pipeline_capabilities", "arguments" => {} }
      })
      caps_payload = JSON.parse(caps_res[:result][:content].first[:text])
      expect(caps_payload["service"]).to eq("media-pipeline")
      expect(caps_payload["mcp_tools"]).not_to be_empty

      doc_res = server.handle_request({
        "jsonrpc" => "2.0",
        "id" => 8,
        "method" => "tools/call",
        "params" => {
          "name" => "media_pipeline_read_context_doc",
          "arguments" => { "key" => "purpose-specification", "max_chars" => 800 }
        }
      })
      doc_payload = JSON.parse(doc_res[:result][:content].first[:text])
      expect(doc_payload["relative_path"]).to eq("docs/purpose-specification.md")
    end

    it "returns isError true for invalid tool calls instead of raising" do
      res = server.handle_request({
        "jsonrpc" => "2.0",
        "id" => 9,
        "method" => "tools/call",
        "params" => { "name" => "nonexistent_tool", "arguments" => {} }
      })
      expect(res[:result][:isError]).to be true
      expect(res[:result][:content].first[:text]).to include("Unknown tool")
    end
  end

  describe "resources and prompts" do
    it "lists and reads JSON and markdown resources" do
      list_res = server.handle_request({ "jsonrpc" => "2.0", "id" => 10, "method" => "resources/list" })
      uris = list_res[:result][:resources].map { |r| r[:uri] }
      expect(uris).to include("media-pipeline://status", "media-pipeline://youtube", "media-pipeline://capabilities", "media-pipeline://docs/purpose-specification")

      read_res = server.handle_request({
        "jsonrpc" => "2.0",
        "id" => 11,
        "method" => "resources/read",
        "params" => { "uri" => "media-pipeline://docs/purpose-specification" }
      })
      content = read_res[:result][:contents].first
      expect(content[:mimeType]).to eq("text/markdown")
      expect(content[:text]).to include("Media Pipeline System")
    end

    it "lists and returns inquiry prompts" do
      list_res = server.handle_request({ "jsonrpc" => "2.0", "id" => 12, "method" => "prompts/list" })
      names = list_res[:result][:prompts].map { |p| p[:name] }
      expect(names).to include("pipeline_health_briefing", "investigate_video", "youtube_quota_and_queue_check")

      get_res = server.handle_request({
        "jsonrpc" => "2.0",
        "id" => 13,
        "method" => "prompts/get",
        "params" => { "name" => "investigate_video", "arguments" => { "identifier" => "mcpVid99999" } }
      })
      expect(get_res[:result][:messages].first[:content][:text]).to include("mcpVid99999")
    end

    it "logs incoming MCP inquiries to JSONL when log_path is configured" do
      Tempfile.create(["mcp_inquiries", ".jsonl"]) do |tmp|
        logged_server = described_class.new(log_path: tmp.path)
        logged_server.handle_request({
          "jsonrpc" => "2.0",
          "id" => 14,
          "method" => "tools/call",
          "params" => { "name" => "media_pipeline_capabilities", "arguments" => {} }
        })

        lines = File.readlines(tmp.path, chomp: true)
        expect(lines.size).to eq(1)
        entry = JSON.parse(lines.first)
        expect(entry["method"]).to eq("tools/call")
        expect(entry["target"]).to eq("media_pipeline_capabilities")
        expect(entry["is_error"]).to be false
      end
    end
  end
end
