# frozen_string_literal: true

require "json"

class MediaPipelineMcpServer
  PROTOCOL_VERSION = "2024-11-05"
  SERVER_VERSION = "2.0.0"

  TOOLS = [
    {
      name: "media_pipeline_status",
      description: "Get real-time operational overview: queue breakdown, YouTube quota, Solid Queue workers, round-robin state, and series targets.",
      inputSchema: { type: "object", properties: {} }
    },
    {
      name: "media_pipeline_list_assets",
      description: "List and filter tracked media assets/videos by status, series target, query text, YouTube video_id, or published state.",
      inputSchema: {
        type: "object",
        properties: {
          status: {
            type: "string",
            enum: %w[all staged hydrating pending enriching processing enriched publishing uploaded processed failed blocked duplicate canceled]
          },
          target: { type: "string", description: "Optional series target slug (e.g., phalanx-duel, ramblin-amblin, the-sound-above)." },
          query: { type: "string", description: "Optional substring match across title, filename, description, or video_id." },
          video_id: { type: "string", description: "Optional exact YouTube video ID." },
          published: { type: "boolean", description: "Filter to assets with (true) or without (false) a YouTube video_id." },
          latest_per_episode: { type: "boolean", default: false, description: "Deduplicate by canonical episode_key, keeping only the newest matching asset per episode." },
          limit: { type: "integer", default: 25, minimum: 1, maximum: 100 }
        }
      }
    },
    {
      name: "media_pipeline_inspect_asset",
      description: "Inspect full dossier for a video/asset by numeric asset_id, YouTube video_id, or filename, including guards, editorial review, auto-grade, events, and transcript.",
      inputSchema: {
        type: "object",
        properties: {
          asset_id: { type: "integer", description: "Numeric MediaAsset ID (legacy parameter supported alongside identifier)." },
          identifier: { type: "string", description: "Asset ID, YouTube video_id, or filename." },
          include_transcript: { type: "boolean", default: false, description: "Include full transcript text in addition to excerpt." },
          events_limit: { type: "integer", default: 15, minimum: 1, maximum: 50 }
        }
      }
    },
    {
      name: "media_pipeline_search_transcripts",
      description: "Search across video transcripts using hybrid lexical + pgvector semantic search, returning matching snippets and timestamped YouTube jump links.",
      inputSchema: {
        type: "object",
        properties: {
          query: { type: "string", description: "Search query text." },
          target: { type: "string", description: "Optional series target slug filter." },
          limit: { type: "integer", default: 10, minimum: 1, maximum: 50 }
        },
        required: ["query"]
      }
    },
    {
      name: "media_pipeline_timeline",
      description: "Trace one or more comma-separated topics chronologically across video transcripts using pgvector + FTS, returning wall-clock timestamps, year buckets, confidence levels, and optional linear recording overlap checks.",
      inputSchema: {
        type: "object",
        properties: {
          topics: { type: "string", description: "Topic or comma-separated topics (e.g., 'software craftsmanship, strangler fig')." },
          target: { type: "string", description: "Optional series target slug filter." },
          from: { type: "string", description: "Optional start year or ISO date (e.g., '2015' or '2015-01-01')." },
          to: { type: "string", description: "Optional end year or ISO date." },
          max_distance: { type: "number", default: 0.48, minimum: 0.1, maximum: 1.0 },
          limit: { type: "integer", default: 60, minimum: 1, maximum: 250 },
          include_overlaps: { type: "boolean", default: false }
        },
        required: ["topics"]
      }
    },
    {
      name: "media_pipeline_youtube_inquiry",
      description: "Inspect YouTube pipeline state: daily quota budget/spend/reset, upload call limits, outbound API telemetry summary, recent API requests, and playlist mappings.",
      inputSchema: {
        type: "object",
        properties: {
          days: { type: "integer", default: 7, minimum: 1, maximum: 90 },
          requests_limit: { type: "integer", default: 20, minimum: 1, maximum: 100 },
          operation: { type: "string", description: "Optional YouTube API operation filter (e.g., upload_video_init, update_video)." },
          error_only: { type: "boolean", default: false }
        }
      }
    },
    {
      name: "media_pipeline_datalake",
      description: "Inspect the sovereign YouTube datalake at 0 API units: synced video coverage, privacy breakdown, playlists, snapshots, and top videos by views.",
      inputSchema: {
        type: "object",
        properties: {
          limit: { type: "integer", default: 20, minimum: 1, maximum: 100 }
        }
      }
    },
    {
      name: "media_pipeline_drift",
      description: "Compare local MediaAsset catalog records against cached youtube_videos at 0 API units, surfacing title/description/privacy/playlist drift and unlinked YouTube orphans.",
      inputSchema: {
        type: "object",
        properties: {
          target: { type: "string", description: "Optional series target slug filter." },
          limit: { type: "integer", default: 50, minimum: 1, maximum: 200 }
        }
      }
    },
    {
      name: "media_pipeline_publish_plan",
      description: "Compute a quota-aware multi-day YouTube publish schedule for enriched assets at 0 API units, respecting round-robin order, guards, and superseded episodes.",
      inputSchema: {
        type: "object",
        properties: {
          target: { type: "string", description: "Optional series target slug filter." },
          include_captions: { type: "boolean", default: true, description: "Model 501-unit captioned publishes (true) or 101-unit deferred-caption publishes (false)." }
        }
      }
    },
    {
      name: "media_pipeline_playlist_taxonomy",
      description: "Classify all channel playlists into 3 tiers (Public Front-Door Series, Historical Archive, Private/Unlisted Reference & Watchlists) and output an approval-gated cleanup and privacy reconciliation plan at 0 API units.",
      inputSchema: { type: "object", properties: {} }
    },
    {
      name: "media_pipeline_query_queues",
      description: "Query detailed queue breakdown, Solid Queue worker heartbeats, failed asset recovery strategies, and blocked holds.",
      inputSchema: { type: "object", properties: {} }
    },
    {
      name: "media_pipeline_blockages",
      description: "Explain blocked, failed, or quota-waiting assets with publication guard evaluations and concrete remediation steps.",
      inputSchema: {
        type: "object",
        properties: {
          target: { type: "string", description: "Optional series target slug filter." },
          statuses: {
            type: "array",
            items: { type: "string", enum: %w[blocked failed enriched] },
            description: "Optional statuses to include (defaults to blocked and failed)."
          }
        }
      }
    },
    {
      name: "media_pipeline_errors",
      description: "List fingerprinted runtime errors from Rails.error mapped to OTel trace IDs and Panoramic View run/journey IDs.",
      inputSchema: {
        type: "object",
        properties: {
          status: { type: "string", enum: %w[unresolved resolved all], description: "Filter by resolution state (default: unresolved)." },
          run_id: { type: "string", description: "Optional Panoramic View run_id filter." },
          limit: { type: "integer", description: "Maximum errors to return (default: 20)." }
        }
      }
    },
    {
      name: "media_pipeline_targets",
      description: "List configured YouTube series targets, playlists, editorial tiers, ephemerality policies, and per-status asset counts.",
      inputSchema: {
        type: "object",
        properties: {
          slug: { type: "string", description: "Optional series slug to inspect a single target." }
        }
      }
    },
    {
      name: "media_pipeline_reports",
      description: "Retrieve recent daily activity reports, overnight production summaries, and YouTube rate-limit history.",
      inputSchema: {
        type: "object",
        properties: {
          limit: { type: "integer", default: 5, minimum: 1, maximum: 30 }
        }
      }
    },
    {
      name: "media_pipeline_health",
      description: "Inspect host metrics (Ruby/Rails, memory, disk), local daemons (web, LLM, embed, PostgreSQL, OTel), queue health, and throughput.",
      inputSchema: { type: "object", properties: {} }
    },
    {
      name: "media_pipeline_capabilities",
      description: "Return self-describing pipeline capabilities: operational tenets, lifecycle stages, swimlanes, CLI commands, MCP tools/resources, and available context docs.",
      inputSchema: { type: "object", properties: {} }
    },
    {
      name: "media_pipeline_read_context_doc",
      description: "Read a pipeline context or specification document by allowlisted key (discover keys via media_pipeline_capabilities).",
      inputSchema: {
        type: "object",
        properties: {
          key: { type: "string", description: "Document key (e.g., purpose-specification, architecture, readme)." },
          max_chars: { type: "integer", default: 12_000, minimum: 500, maximum: 50_000 }
        },
        required: ["key"]
      }
    },
    {
      name: "media_pipeline_trigger_scan",
      description: "Trigger an immediate background scan of all Maildir ingress queues.",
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

  RESOURCES = [
    {
      uri: "media-pipeline://status",
      name: "Pipeline Operational Overview",
      description: "Live queue counts, YouTube quota, Solid Queue workers, and target summary.",
      mimeType: "application/json"
    },
    {
      uri: "media-pipeline://youtube",
      name: "YouTube Quota & API Telemetry",
      description: "Current YouTube quota budget, cooldown status, API request telemetry, and playlist mappings.",
      mimeType: "application/json"
    },
    {
      uri: "media-pipeline://datalake",
      name: "YouTube Sovereign Datalake",
      description: "Zero-API-cost snapshot of cached YouTube videos, playlists, privacy breakdown, and top views.",
      mimeType: "application/json"
    },
    {
      uri: "media-pipeline://plan",
      name: "Quota-Aware YouTube Publish Plan",
      description: "Multi-day release schedule for enriched assets based on remaining daily quota and series cadence.",
      mimeType: "application/json"
    },
    {
      uri: "media-pipeline://taxonomy",
      name: "YouTube 3-Tier Playlist Taxonomy & Cleanup Plan",
      description: "Zero-API-cost 3-tier playlist classification and approval-gated cleanup/privacy reconciliation plan.",
      mimeType: "application/json"
    },
    {
      uri: "media-pipeline://targets",
      name: "Series Targets & Playlists",
      description: "Configured MediaTarget series tracks, editorial tiers, and asset breakdowns.",
      mimeType: "application/json"
    },
    {
      uri: "media-pipeline://blockages",
      name: "Active Blockages & Holds",
      description: "Structured blockage analysis and remediation guidance for blocked and failed assets.",
      mimeType: "application/json"
    },
    {
      uri: "media-pipeline://reports/latest",
      name: "Latest Daily Activity Reports",
      description: "Recent daily activity reports and overnight production snapshots.",
      mimeType: "application/json"
    },
    {
      uri: "media-pipeline://capabilities",
      name: "Pipeline Capabilities & Context Catalog",
      description: "Self-describing stages, swimlanes, operational tenets, CLI commands, MCP tools, and context docs.",
      mimeType: "application/json"
    },
    {
      uri: "media-pipeline://docs/purpose-specification",
      name: "Purpose Specification",
      description: "Core mission, operational tenets, and lifecycle administration contract.",
      mimeType: "text/markdown"
    },
    {
      uri: "media-pipeline://docs/architecture",
      name: "Architecture Overview",
      description: "Two-tier local NVMe and Google Drive storage and processing architecture.",
      mimeType: "text/markdown"
    }
  ].freeze

  PROMPTS = [
    {
      name: "pipeline_health_briefing",
      description: "Generate a concise operator briefing covering queue depth, YouTube quota, active blockages, and worker health.",
      arguments: []
    },
    {
      name: "investigate_video",
      description: "Inspect a specific video or asset by ID, YouTube video ID, or filename and summarize its publication readiness and blockers.",
      arguments: [
        { name: "identifier", description: "MediaAsset ID, YouTube video_id, or filename.", required: true }
      ]
    },
    {
      name: "youtube_quota_and_queue_check",
      description: "Analyze YouTube quota consumption, remaining daily capacity, and which enriched videos are queued next.",
      arguments: []
    }
  ].freeze

  def initialize(input: $stdin, output: $stdout, log_path: default_log_path)
    @input = input
    @output = output
    @log_path = log_path
  end

  def run
    while (line = @input.gets)
      line = line.strip
      next if line.empty?

      request = begin
        JSON.parse(line)
      rescue JSON::ParserError
        nil
      end
      next unless request.is_a?(Hash)

      response = handle_request(request)
      @output.puts(JSON.generate(response)) if response
    end
  end

  def handle_request(req)
    method = req["method"]
    id = req["id"]

    # JSON-RPC notifications have no id and must not receive a response.
    return nil if method.to_s.start_with?("notifications/") || (id.nil? && method == "initialized")

    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    response = case method
    when "initialize"
      {
        jsonrpc: "2.0",
        id: id,
        result: {
          protocolVersion: PROTOCOL_VERSION,
          capabilities: {
            tools: {},
            resources: {},
            prompts: {}
          },
          serverInfo: { name: "media-pipeline-mcp", version: SERVER_VERSION }
        }
      }
    when "server/discover"
      {
        jsonrpc: "2.0",
        id: id,
        result: {
          protocolVersion: PROTOCOL_VERSION,
          serverInfo: { name: "media-pipeline-mcp", version: SERVER_VERSION },
          capabilities: {
            tools: {},
            resources: {},
            prompts: {}
          },
          tools: TOOLS,
          resources: RESOURCES,
          prompts: PROMPTS
        }
      }
    when "ping"
      { jsonrpc: "2.0", id: id, result: {} }
    when "tools/list"
      { jsonrpc: "2.0", id: id, result: { tools: TOOLS } }
    when "tools/call"
      handle_tool_call(id, req.dig("params", "name"), req.dig("params", "arguments") || {})
    when "resources/list"
      { jsonrpc: "2.0", id: id, result: { resources: RESOURCES } }
    when "resources/read"
      handle_resource_read(id, req.dig("params", "uri"))
    when "prompts/list"
      { jsonrpc: "2.0", id: id, result: { prompts: PROMPTS } }
    when "prompts/get"
      handle_prompt_get(id, req.dig("params", "name"), req.dig("params", "arguments") || {})
    else
      { jsonrpc: "2.0", id: id, error: { code: -32601, message: "Method not found: #{method}" } }
    end

    log_inquiry(req, response, started)
    response
  end

  private

  def handle_tool_call(id, name, args)
    is_error = false
    result_text = begin
      dispatch_tool(name, args)
    rescue StandardError => e
      is_error = true
      JSON.pretty_generate({ error: e.message, tool: name })
    end

    payload = { content: [{ type: "text", text: result_text }] }
    payload[:isError] = true if is_error
    { jsonrpc: "2.0", id: id, result: payload }
  end

  def dispatch_tool(name, args)
    case name
    when "media_pipeline_status"
      JSON.pretty_generate(PipelineInquiryService.overview)
    when "media_pipeline_list_assets"
      JSON.pretty_generate(
        PipelineInquiryService.videos(
          status: args["status"],
          target: args["target"],
          query: args["query"],
          video_id: args["video_id"],
          published: args.key?("published") ? args["published"] : nil,
          latest_per_episode: args["latest_per_episode"] == true,
          limit: args["limit"] || PipelineInquiryService::DEFAULT_LIST_LIMIT
        )
      )
    when "media_pipeline_inspect_asset"
      identifier = args["identifier"].presence || args["asset_id"]
      raise ArgumentError, "Provide either identifier or asset_id" if identifier.blank?

      dossier = PipelineInquiryService.video(
        identifier,
        include_transcript: args["include_transcript"] == true,
        events_limit: args["events_limit"] || 15
      )
      dossier ? JSON.pretty_generate(dossier) : JSON.pretty_generate({ error: "Asset not found", identifier: identifier })
    when "media_pipeline_search_transcripts"
      raise ArgumentError, "query is required" if args["query"].to_s.strip.blank?

      JSON.pretty_generate(
        PipelineInquiryService.search_transcripts(
          args["query"],
          target: args["target"],
          limit: args["limit"] || PipelineInquiryService::DEFAULT_SEARCH_LIMIT
        )
      )
    when "media_pipeline_timeline"
      raise ArgumentError, "topics is required" if args["topics"].to_s.strip.blank?

      JSON.pretty_generate(
        PipelineInquiryService.timeline(
          topics: args["topics"],
          target: args["target"],
          from: args["from"],
          to: args["to"],
          max_distance: args["max_distance"],
          limit: args["limit"] || 60,
          include_overlaps: args["include_overlaps"] == true
        )
      )
    when "media_pipeline_youtube_inquiry"
      JSON.pretty_generate(
        PipelineInquiryService.youtube(
          days: args["days"] || 7,
          requests_limit: args["requests_limit"] || 20,
          operation: args["operation"],
          error_only: args["error_only"] == true
        )
      )
    when "media_pipeline_datalake"
      JSON.pretty_generate(PipelineInquiryService.datalake(limit: args["limit"] || 20))
    when "media_pipeline_drift"
      JSON.pretty_generate(PipelineInquiryService.drift(target: args["target"], limit: args["limit"] || 50))
    when "media_pipeline_publish_plan"
      include_captions = args.key?("include_captions") ? args["include_captions"] != false : true
      JSON.pretty_generate(PipelineInquiryService.plan(include_captions: include_captions, target: args["target"]))
    when "media_pipeline_playlist_taxonomy"
      JSON.pretty_generate(PipelineInquiryService.taxonomy)
    when "media_pipeline_query_queues"
      JSON.pretty_generate(PipelineInquiryService.queues)
    when "media_pipeline_blockages"
      JSON.pretty_generate(
        PipelineInquiryService.blockages(
          target: args["target"],
          statuses: args["statuses"]
        )
      )
    when "media_pipeline_errors"
      status = args["status"].presence || "unresolved"
      scope = PipelineError.recent_first
      scope = status == "unresolved" ? scope.unresolved : (status == "resolved" ? scope.where.not(resolved_at: nil) : scope)
      scope = scope.where(panoramic_run_id: args["run_id"]) if args["run_id"].present?
      rows = scope.limit((args["limit"] || 20).to_i).map do |err|
        {
          id: err.id,
          exception_class: err.exception_class,
          message: err.message,
          occurrences_count: err.occurrences_count,
          handled: err.handled?,
          source: err.source,
          last_trace_id: err.last_trace_id,
          jaeger_trace_url: err.jaeger_trace_url,
          panoramic_run_id: err.panoramic_run_id,
          panoramic_journey_id: err.panoramic_journey_id,
          panoramic_point_id: err.panoramic_point_id,
          panoramic_stage: err.panoramic_stage,
          panoramic_last_gate_id: err.panoramic_last_gate_id,
          panoramic_last_gate_decision: err.panoramic_last_gate_decision,
          media_asset_id: err.media_asset_id,
          app_backtrace: Array(err.app_backtrace).first(5)
        }
      end
      JSON.pretty_generate({ count: rows.size, status: status, errors: rows })
    when "media_pipeline_targets"
      JSON.pretty_generate(PipelineInquiryService.targets(slug: args["slug"]))
    when "media_pipeline_reports"
      JSON.pretty_generate(PipelineInquiryService.reports(limit: args["limit"] || 5))
    when "media_pipeline_health"
      JSON.pretty_generate(PipelineInquiryService.health)
    when "media_pipeline_capabilities"
      JSON.pretty_generate(PipelineInquiryService.capabilities)
    when "media_pipeline_read_context_doc"
      doc = PipelineInquiryService.read_context_doc(
        args["key"],
        max_chars: args["max_chars"] || PipelineInquiryService::DEFAULT_DOC_MAX_CHARS
      )
      doc ? JSON.pretty_generate(doc) : JSON.pretty_generate({ error: "Unknown context doc key", key: args["key"] })
    when "media_pipeline_trigger_scan"
      flow_meta = PanoramicFlowPillar.flow_for_mcp_tool(name)
      PanoramicFlowPillar.with_pillar(
        surface: "mcp",
        boundary_uri: "mcp://tool/#{name}",
        flow_id: flow_meta&.dig(:flow_id),
        actor_kind: "mcp_agent",
        trigger: name
      ) do |pillar|
        ScanIntakeQueuesJob.perform_later
        JSON.pretty_generate({
          status: "scheduled",
          job: "ScanIntakeQueuesJob",
          ingress_id: pillar["pillar_ingress_id"]
        })
      end
    when "media_pipeline_retry_asset"
      flow_meta = PanoramicFlowPillar.flow_for_mcp_tool(name)
      PanoramicFlowPillar.with_pillar(
        surface: "mcp",
        boundary_uri: "mcp://tool/#{name}",
        flow_id: flow_meta&.dig(:flow_id),
        actor_kind: "mcp_agent",
        trigger: name
      ) do |pillar|
        res = PipelineOperationsService.retry_asset(args["asset_id"], force: args["force"] == true)
        JSON.pretty_generate({
          status: res[:status],
          asset_id: res[:asset]&.id,
          filename: res[:asset]&.filename,
          message: res[:message],
          ingress_id: pillar["pillar_ingress_id"]
        })
      end
    else
      raise ArgumentError, "Unknown tool: #{name}"
    end
  end

  def handle_resource_read(id, uri)
    case uri
    when "media-pipeline://status"
      resource_response(id, uri, "application/json", JSON.pretty_generate(PipelineInquiryService.overview))
    when "media-pipeline://youtube"
      resource_response(id, uri, "application/json", JSON.pretty_generate(PipelineInquiryService.youtube))
    when "media-pipeline://datalake"
      resource_response(id, uri, "application/json", JSON.pretty_generate(PipelineInquiryService.datalake))
    when "media-pipeline://plan"
      resource_response(id, uri, "application/json", JSON.pretty_generate(PipelineInquiryService.plan))
    when "media-pipeline://taxonomy"
      resource_response(id, uri, "application/json", JSON.pretty_generate(PipelineInquiryService.taxonomy))
    when "media-pipeline://targets"
      resource_response(id, uri, "application/json", JSON.pretty_generate(PipelineInquiryService.targets))
    when "media-pipeline://blockages"
      resource_response(id, uri, "application/json", JSON.pretty_generate(PipelineInquiryService.blockages))
    when "media-pipeline://reports/latest"
      resource_response(id, uri, "application/json", JSON.pretty_generate(PipelineInquiryService.reports(limit: 5)))
    when "media-pipeline://capabilities"
      resource_response(id, uri, "application/json", JSON.pretty_generate(PipelineInquiryService.capabilities))
    when /\Amedia-pipeline:\/\/docs\/([a-z0-9_\/-]+)\z/
      doc = PipelineInquiryService.read_context_doc(Regexp.last_match(1))
      if doc
        resource_response(id, uri, "text/markdown", doc[:content])
      else
        { jsonrpc: "2.0", id: id, error: { code: -32002, message: "Resource not found: #{uri}" } }
      end
    else
      { jsonrpc: "2.0", id: id, error: { code: -32002, message: "Resource not found: #{uri}" } }
    end
  end

  def resource_response(id, uri, mime_type, text)
    {
      jsonrpc: "2.0",
      id: id,
      result: {
        contents: [
          {
            uri: uri,
            mimeType: mime_type,
            text: text
          }
        ]
      }
    }
  end

  def handle_prompt_get(id, name, args)
    case name
    when "pipeline_health_briefing"
      prompt_response(
        id,
        "Operator briefing for the media pipeline",
        "Use media_pipeline_status, media_pipeline_blockages, and media_pipeline_health to produce a concise briefing covering queue depth, YouTube quota remaining and reset time, worker liveness, and any operator-actionable holds."
      )
    when "investigate_video"
      identifier = args["identifier"].to_s.strip
      prompt_response(
        id,
        "Investigate media asset or YouTube video",
        "Call media_pipeline_inspect_asset with identifier '#{identifier}' and explain its lifecycle state, YouTube publication status, active publication guards, editorial review status, and next safe action."
      )
    when "youtube_quota_and_queue_check"
      prompt_response(
        id,
        "YouTube quota and publish queue analysis",
        "Call media_pipeline_youtube_inquiry and media_pipeline_list_assets(status: 'enriched') to summarize daily quota consumption, remaining upload capacity, recent API errors, and which videos are waiting to publish."
      )
    else
      { jsonrpc: "2.0", id: id, error: { code: -32602, message: "Unknown prompt: #{name}" } }
    end
  end

  def prompt_response(id, description, text)
    {
      jsonrpc: "2.0",
      id: id,
      result: {
        description: description,
        messages: [
          {
            role: "user",
            content: { type: "text", text: text }
          }
        ]
      }
    }
  end

  def default_log_path
    return nil if defined?(Rails) && Rails.env.test?

    Rails.root.join("log", "mcp_inquiries.jsonl").to_s
  end

  def log_inquiry(req, response, started)
    return if @log_path.blank?

    elapsed_ms = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000.0).round(1)
    entry = {
      timestamp: Time.current.utc.iso8601,
      pid: Process.pid,
      method: req["method"],
      target: req.dig("params", "name") || req.dig("params", "uri"),
      arguments: req.dig("params", "arguments"),
      duration_ms: elapsed_ms,
      is_error: response[:error].present? || response.dig(:result, :isError) == true,
      error: response.dig(:error, :message)
    }.compact

    FileUtils.mkdir_p(File.dirname(@log_path))
    File.open(@log_path, "a") { |f| f.puts(JSON.generate(entry)) }
  rescue StandardError
    nil
  end
end
