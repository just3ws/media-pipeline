#!/usr/bin/env ruby
# frozen_string_literal: true

# bin/mcp_server.rb
# Model Context Protocol (MCP) stdio server for Media Publication Pipeline

if ARGV.include?("-h") || ARGV.include?("--help")
  puts "Usage: mp mcp or mp-mcp"
  puts ""
  puts "Runs the Model Context Protocol (MCP) stdio server for Media Publication Pipeline."
  puts "Accepts JSON-RPC 2.0 requests over stdin and emits responses to stdout."
  exit 0
end

# Ensure all Rails/OTel boot output goes to stderr so stdout remains pure JSON-RPC
original_stdout = $stdout.dup
$stdout.reopen($stderr)

require_relative "../config/environment"
require "json"

# Restore stdout for pure JSON-RPC responses
$stdout.reopen(original_stdout)
$stdout.sync = true
$stdin.sync = true

class MediaPipelineMcpServer
  PROTOCOL_VERSION = "2024-11-05"

  TOOLS = [
    {
      name: "media_pipeline_status",
      description: "Get real-time operational status, queue breakdown, YouTube quota, and OpenTelemetry health.",
      inputSchema: { type: "object", properties: {} }
    },
    {
      name: "media_pipeline_list_assets",
      description: "List tracked media assets filtered by status (pending, processing, blocked, failed, processed).",
      inputSchema: {
        type: "object",
        properties: {
          status: { type: "string", enum: %w[pending processing blocked failed processed all] },
          limit: { type: "integer", default: 20 }
        }
      }
    },
    {
      name: "media_pipeline_inspect_asset",
      description: "Inspect detailed metadata, error backtrace, transcript text, and sidecar data for an asset.",
      inputSchema: {
        type: "object",
        properties: {
          asset_id: { type: "integer" }
        },
        required: ["asset_id"]
      }
    },
    {
      name: "media_pipeline_trigger_scan",
      description: "Trigger an immediate background scan of all Maildir ingress queues.",
      inputSchema: { type: "object", properties: {} }
    },
    {
      name: "media_pipeline_query_queues",
      description: "Query detailed queue breakdown, Solid Queue worker heartbeats, failed asset recovery strategies, and blocked holds.",
      inputSchema: { type: "object", properties: {} }
    },
    {
      name: "media_pipeline_retry_asset",
      description: "Intelligently retry or resume an asset using Strategy A (resumable upload), Strategy B (publish enriched), or Strategy C (re-hydrate).",
      inputSchema: {
        type: "object",
        properties: {
          asset_id: { type: "integer" },
          force: { type: "boolean", default: false }
        },
        required: ["asset_id"]
      }
    }
  ].freeze

  def run
    while (line = $stdin.gets)
      line = line.strip
      next if line.empty?

      request = JSON.parse(line) rescue nil
      next unless request

      response = handle_request(request)
      $stdout.puts(JSON.generate(response)) if response
    end
  end

  private

  def handle_request(req)
    method = req["method"]
    id = req["id"]

    case method
    when "initialize"
      {
        jsonrpc: "2.0",
        id: id,
        result: {
          protocolVersion: PROTOCOL_VERSION,
          capabilities: { tools: {} },
          serverInfo: { name: "media-pipeline-mcp", version: "1.0.0" }
        }
      }
    when "tools/list"
      { jsonrpc: "2.0", id: id, result: { tools: TOOLS } }
    when "tools/call"
      handle_tool_call(id, req.dig("params", "name"), req.dig("params", "arguments") || {})
    else
      { jsonrpc: "2.0", id: id, error: { code: -32601, message: "Method not found" } }
    end
  end

  def handle_tool_call(id, name, args)
    result_text = case name
                  when "media_pipeline_status"
                    counts = MediaAsset.group(:status).count
                    JSON.pretty_generate({
                      service: "media-pipeline",
                      host: PipelineConfigService.host,
                      port: PipelineConfigService.port,
                      queues: counts,
                      targets: MediaTarget.pluck(:slug, :series_name).to_h
                    })
                  when "media_pipeline_list_assets"
                    status = args["status"] || "all"
                    limit = [args["limit"] || 20, 50].min
                    scope = status == "all" ? MediaAsset.all : MediaAsset.where(status: status)
                    assets = scope.order(updated_at: :desc).limit(limit).map do |a|
                      {
                        id: a.id,
                        filename: a.filename,
                        title: a.title,
                        status: a.status,
                        target: a.media_target&.slug,
                        video_id: a.video_id,
                        error: a.error_message
                      }
                    end
                    JSON.pretty_generate(assets)
                  when "media_pipeline_inspect_asset"
                    asset = MediaAsset.find_by(id: args["asset_id"])
                    if asset
                      JSON.pretty_generate(asset.as_json)
                    else
                      "Asset not found with ID #{args['asset_id']}"
                    end
                  when "media_pipeline_trigger_scan"
                    ScanIntakeQueuesJob.perform_later
                    "ScanIntakeQueuesJob scheduled successfully."
                  when "media_pipeline_query_queues"
                    JSON.pretty_generate(PipelineOperationsService.queue_report)
                  when "media_pipeline_retry_asset"
                    res = PipelineOperationsService.retry_asset(args["asset_id"], force: args["force"] == true)
                    JSON.pretty_generate({
                      status: res[:status],
                      asset_id: res[:asset]&.id,
                      filename: res[:asset]&.filename,
                      message: res[:message]
                    })
                  else
                    "Unknown tool: #{name}"
                  end

    {
      jsonrpc: "2.0",
      id: id,
      result: {
        content: [{ type: "text", text: result_text }]
      }
    }
  end
end

MediaPipelineMcpServer.new.run if __FILE__ == $PROGRAM_NAME
