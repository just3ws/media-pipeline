# frozen_string_literal: true

class PipelineInquiryService
  MAX_LIST_LIMIT = 100
  DEFAULT_LIST_LIMIT = 25
  DEFAULT_SEARCH_LIMIT = 10
  DEFAULT_DOC_MAX_CHARS = 12_000

  CORE_TENETS = [
    {
      name: "Zero Permanent Local Disk Footprint",
      summary: "Raw video masters live in Google Drive (My Drive/ai/media-pipeline) and are archived and evicted locally after publish."
    },
    {
      name: "Single-Worker Serial Concurrency",
      summary: "Hydration, enrichment, and publication lanes each enforce a 1-item WIP limit to protect Apple Silicon thermals and memory."
    },
    {
      name: "FIFO Queue Discipline",
      summary: "Candidates are sequenced by recording file age so newer uploads do not starve older recordings."
    },
    {
      name: "Bidirectional Metadata Sovereignty",
      summary: "Titles, descriptions, tags, and transcripts persist locally in PostgreSQL and YAML sidecars and sync cleanly with YouTube."
    },
    {
      name: "Guarded Editorial & Technical Publication",
      summary: "Assets pass AV auto-grading, content-identity checks, and target-tier editorial review gates before YouTube upload."
    },
    {
      name: "Local Sovereign AI & Hybrid Search",
      summary: "Transcription, embeddings (pgvector), and transcript search run locally on Apple Silicon with timestamped YouTube jump links."
    }
  ].freeze

  CLI_CAPABILITIES = [
    { command: "mp capabilities", category: "discovery", summary: "Emit the machine- and human-readable pipeline capabilities and discovery manifest (CLI, MCP, REST, GraphQL, docs)." },
    { command: "mp datalake", category: "datalake", summary: "Sync, seed, and query the sovereign YouTube datalake (status, drift, quota-aware publish plan)." },
    { command: "mp inquire", category: "inquiry", summary: "Unified read-only inquiry CLI for pipeline status, videos, transcripts, YouTube quota, datalake, drift, plan, blockages, targets, reports, health, and docs." },
    { command: "mp mcp", category: "mcp", summary: "Model Context Protocol (MCP) stdio server exposing pipeline inquiry tools, resources, and prompts." },
    { command: "mp status", category: "operations", summary: "Real-time queue metrics, worker status, and YouTube quota." },
    { command: "mp query", category: "operations", summary: "Detailed queue breakdown, Solid Queue worker heartbeats, failed assets, and blocked holds." },
    { command: "mp assets", category: "catalog", summary: "List and export media assets in TSV or JSON format." },
    { command: "mp youtube", category: "youtube", summary: "Inspect outbound YouTube Data API v3 request logs, latency, errors, and quota usage." },
    { command: "mp quota", category: "youtube", summary: "Calculate quota cost and remaining daily YouTube publication capacity." },
    { command: "mp blockages", category: "diagnostics", summary: "Explain blocked and failed assets with concrete remediation paths." },
    { command: "mp review", category: "editorial", summary: "List, inspect, clear, and batch-release editorial review holds." },
    { command: "mp report", category: "reporting", summary: "Inspect daily activity reports, overnight production, and rate-limit timeline." },
    { command: "mp metadata", category: "catalog", summary: "Inspect, edit, and propagate video titles, descriptions, and tags." },
    { command: "mp supersede", category: "catalog", summary: "Retire legacy, archived, or rough-cut videos to unlisted with canonical YouTube redirects and series canonization." },
    { command: "mp playlists", category: "youtube", summary: "Preview or synchronize configured YouTube playlist descriptions." },
    { command: "mp reconcile", category: "youtube", summary: "Compare local catalog records with YouTube or resolve uncertain uploads." },
    { command: "mp drive", category: "storage", summary: "Audit, reconcile, evict, and sync Google Drive workspaces and NotebookLM corpus." },
    { command: "mp panoramic", category: "observability", summary: "Export the governed Panoramic inventory and inspect journeys, runs, and SLO calibration." },
    { command: "mp diagrams", category: "visualization", summary: "Compile/check D2 pipeline topology diagrams from Panoramic YAML flows and render Graphviz DOT lineage DAGs." },
    { command: "mp export", category: "publishing", summary: "Export canonical (non-quarantined) transcripts and monographs to Typst PDF, Pandoc EPUB3, Markdown, and Markmap HTML." },
    { command: "mp verify-proof", category: "verification", summary: "Machine-check Panoramic View SMT-LIB2 formal proofs via Z3 and model-check YAML flow decision-totality." },
    { command: "mp service doctor", category: "operations", summary: "Run 10-subsystem preflight diagnostics and service lifecycle checks." }
  ].freeze

  class << self
    def overview
      status = PipelineStatusService.payload
      workers = active_workers
      quota = enrich_quota(status[:quota])

      {
        service: status[:service],
        timestamp: status[:timestamp],
        host: status[:host],
        port: status[:port],
        public_url: PipelineConfigService.public_url,
        queue_paused: status[:queue_paused],
        queues: status[:queues],
        quota: quota,
        workers: workers,
        round_robin: status[:round_robin],
        identity_coverage: status[:identity_coverage],
        targets: status[:targets],
        recent_assets: status[:recent_events]
      }
    end

    def videos(status: nil, target: nil, query: nil, video_id: nil, published: nil, latest_per_episode: false, limit: DEFAULT_LIST_LIMIT)
      clamped_limit = clamp_limit(limit, default: DEFAULT_LIST_LIMIT)
      scope = MediaAsset.includes(:media_target, :editorial_review).order(updated_at: :desc, id: :desc)

      if status.present? && status.to_s != "all"
        scope = scope.where(status: status.to_s)
      end

      if target.present?
        scope = scope.joins(:media_target).where(media_targets: { slug: target.to_s })
      end

      if video_id.present?
        scope = scope.where(video_id: video_id.to_s.strip)
      end

      if published == true
        scope = scope.where.not(video_id: [nil, ""])
      elsif published == false
        scope = scope.where(video_id: [nil, ""])
      end

      if query.present?
        pattern = "%#{ActiveRecord::Base.sanitize_sql_like(query.to_s.strip.downcase)}%"
        scope = scope.where(
          "LOWER(COALESCE(media_assets.title, '')) LIKE :q " \
          "OR LOWER(COALESCE(media_assets.filename, '')) LIKE :q " \
          "OR LOWER(COALESCE(media_assets.description, '')) LIKE :q " \
          "OR LOWER(COALESCE(media_assets.video_id, '')) LIKE :q",
          q: pattern
        )
      end

      if latest_per_episode == true
        # ponytail: in-memory dedupe over filtered target/query scope; if a single
        # unfiltered catalog exceeds ~5k rows, promote episode_key to an indexed column.
        deduped = []
        seen_keys = {}
        scope.each do |asset|
          key = episode_key_for(asset)
          dedupe_id = key.present? ? "#{asset.media_target_id}:#{key}" : "asset:#{asset.id}"
          next if seen_keys[dedupe_id]

          seen_keys[dedupe_id] = true
          deduped << asset
        end
        total_matched = deduped.size
        records = deduped.first(clamped_limit)
      else
        total_matched = scope.count
        records = scope.limit(clamped_limit).to_a
      end

      {
        total_matched: total_matched,
        returned: records.size,
        filters: {
          status: status.presence || "all",
          target: target.presence,
          query: query.presence,
          video_id: video_id.presence,
          published: published,
          latest_per_episode: latest_per_episode == true ? true : nil,
          limit: clamped_limit
        }.compact,
        videos: records.map { |asset| summarize_video(asset) }
      }
    end

    def video(identifier, include_transcript: false, events_limit: 15)
      asset = find_asset(identifier)
      return nil unless asset

      guard_report = MediaPublicationGuardService.new.call(asset)
      review = asset.editorial_review
      auto_grade = asset.sidecar_data.to_h["auto_grade"]
      transcript_text = asset.transcript_text.to_s
      events_cap = clamp_limit(events_limit, default: 15, max: 50)
      recent_events = asset.media_asset_events.recent.limit(events_cap).map do |event|
        {
          id: event.id,
          event_type: event.event_type,
          created_at: event.created_at&.iso8601,
          details: event.details
        }
      end

      transcript_payload = {
        present: transcript_text.present?,
        vtt_present: asset.transcript_vtt.present?,
        word_count: transcript_text.present? ? transcript_text.split.size : 0,
        chunk_count: asset.chunks.count,
        excerpt: transcript_text.present? ? transcript_text[0, 500] : nil
      }
      transcript_payload[:full_text] = transcript_text if include_transcript && transcript_text.present?

      {
        id: asset.id,
        episode_key: episode_key_for(asset),
        filename: asset.filename,
        title: asset.title,
        description: asset.description,
        tags: Array(asset.tags),
        status: asset.status,
        privacy: asset.privacy,
        video_id: asset.video_id,
        youtube_url: youtube_url_for(asset.video_id),
        youtube_playlist_id: asset.youtube_playlist_id,
        target: asset.media_target ? {
          slug: asset.media_target.slug,
          series_name: asset.media_target.series_name,
          channel_handle: asset.media_target.channel_handle,
          playlist_id: asset.media_target.playlist_id,
          editorial_tier: asset.media_target.editorial_tier&.to_s
        } : nil,
        duration_seconds: asset.duration_seconds,
        file_size_bytes: asset.file_size_bytes,
        file_path: asset.file_path,
        content_sha256: asset.content_sha256,
        duplicate_of_id: asset.duplicate_of_id,
        source_storage: asset.respond_to?(:source_storage) ? asset.source_storage : nil,
        published_at: asset.published_at&.iso8601,
        created_at: asset.created_at&.iso8601,
        updated_at: asset.updated_at&.iso8601,
        error_message: asset.error_message,
        publication_guards: {
          blocking_count: guard_report[:blocking_guards].size,
          primary_guard: guard_report[:primary_guard],
          blocking_guards: guard_report[:blocking_guards],
          transcription_bypass_available: guard_report[:transcription_bypass_available]
        },
        editorial_review: review ? {
          decision: review.decision,
          recording_quality: review.recording_quality,
          consent_status: review.consent_status,
          rights_status: review.rights_status,
          sensitive_content_status: review.sensitive_content_status,
          metadata_approved: review.metadata_approved?,
          publication_cleared: review.publication_cleared?,
          reviewer: review.reviewer,
          rationale: review.rationale,
          reviewed_at: review.reviewed_at&.iso8601
        } : nil,
        auto_grade: auto_grade.is_a?(Hash) ? auto_grade["overall"] : nil,
        companion_notes: {
          social_copy: asset.social_copy,
          publication_notes: asset.publication_notes,
          lessons_learned: asset.lessons_learned
        }.compact,
        transcript: transcript_payload,
        recent_events: recent_events
      }
    end

    def search_transcripts(query, target: nil, limit: DEFAULT_SEARCH_LIMIT)
      cleaned = query.to_s.strip
      return { query: cleaned, target: target.presence, count: 0, mode: "empty", results: [] } if cleaned.blank?

      clamped_limit = clamp_limit(limit, default: DEFAULT_SEARCH_LIMIT, max: 50)
      target_record = target.present? ? MediaTarget.find_by(slug: target.to_s) : nil
      if target.present? && target_record.nil?
        return { query: cleaned, target: target.to_s, count: 0, mode: "unknown_target", results: [] }
      end

      mode = "hybrid_rrf"
      results = begin
        MediaSearchService.search(cleaned, limit: clamped_limit, target_id: target_record&.id)
      rescue StandardError
        mode = "lexical_fallback"
        []
      end

      if results.empty?
        fallback = lexical_asset_transcript_fallback(cleaned, target_record: target_record, limit: clamped_limit)
        if fallback.any?
          mode = "transcript_substring_fallback"
          results = fallback
        end
      end

      {
        query: cleaned,
        target: target_record&.slug,
        mode: mode,
        count: results.size,
        results: results
      }
    end

    def timeline(topics:, target: nil, from: nil, to: nil, max_distance: nil, limit: 60, include_overlaps: false)
      TranscriptTimelineService.query(
        topics: topics,
        target_slug: target.presence,
        from: from,
        to: to,
        max_distance: max_distance,
        limit: clamp_limit(limit, default: 60, max: 250),
        include_overlaps: include_overlaps
      )
    end

    def youtube(days: 7, requests_limit: 20, operation: nil, error_only: false)
      days_i = clamp_limit(days, default: 7, max: 90)
      req_limit = clamp_limit(requests_limit, default: 20, max: 100)

      in_cooldown = YoutubeQuotaService.in_cooldown?
      remaining = YoutubeQuotaService.remaining_units
      upload_calls_remaining = YoutubeQuotaService.remaining_video_upload_calls
      quota = {
        daily_budget: YoutubeQuotaService.daily_budget,
        spent_today: YoutubeQuotaService.current_spent_units,
        remaining_units: remaining,
        video_insert_daily_limit: YoutubeQuotaService.daily_video_upload_limit,
        video_insert_calls_used: YoutubeQuotaService.current_video_upload_calls,
        video_insert_calls_remaining: upload_calls_remaining,
        in_cooldown: in_cooldown,
        quota_exhausted: in_cooldown || remaining <= 0 || upload_calls_remaining <= 0,
        can_afford_publish: YoutubeQuotaService.can_afford?(:publish),
        publish_unit_cost: PipelineConfigService.publish_unit_cost,
        next_reset_at: YoutubeQuotaService.next_reset_time.iso8601,
        reset_local_display: PipelineConfigService.reset_local_display,
        costs: PipelineConfigService.quota_costs
      }

      playlists = MediaTarget.order(:slug).map do |t|
        {
          slug: t.slug,
          series_name: t.series_name,
          channel_handle: t.channel_handle,
          playlist_id: t.playlist_id,
          vault_playlist_id: t.vault_playlist_id,
          default_privacy: t.default_privacy,
          ephemerality_enabled: t.ephemerality_enabled?
        }
      end

      {
        generated_at: Time.current.iso8601,
        quota: quota,
        video_counts: {
          published_with_video_id: MediaAsset.where.not(video_id: [nil, ""]).count,
          enriched_ready: MediaAsset.where(status: :enriched).count,
          publishing: MediaAsset.where(status: [:publishing, :uploaded]).count,
          processed: MediaAsset.where(status: :processed).count
        },
        playlists: playlists,
        telemetry_summary: YoutubeRequestLoggerService.summary(days: days_i),
        recent_requests: YoutubeRequestLoggerService.read_entries(
          limit: req_limit,
          days: days_i,
          operation: operation,
          error_only: error_only == true
        )
      }
    end

    def queues
      report = PipelineOperationsService.queue_report
      report.merge(
        queue_paused: queue_paused?,
        quota_exhausted: YoutubeQuotaService.in_cooldown? || YoutubeQuotaService.remaining_units <= 0
      )
    end

    def blockages(target: nil, statuses: nil)
      BlockageReportService.new.call(
        target_slug: target.presence,
        statuses: statuses.presence || BlockageReportService::REPORTABLE_STATUSES
      )
    end

    def targets(slug: nil)
      scope = MediaTarget.order(:slug)
      scope = scope.where(slug: slug.to_s) if slug.present?
      counts_by_target_and_status = MediaAsset.group(:media_target_id, :status).count

      items = scope.map do |t|
        status_counts = {}
        counts_by_target_and_status.each do |(tid, st), count|
          status_counts[st] = count if tid == t.id
        end

        {
          slug: t.slug,
          series_name: t.series_name,
          channel_handle: t.channel_handle,
          archetype: t.archetype,
          editorial_tier: t.editorial_tier&.to_s,
          default_privacy: t.default_privacy,
          playlist_id: t.playlist_id,
          vault_playlist_id: t.vault_playlist_id,
          ephemerality_enabled: t.ephemerality_enabled?,
          test_only: t.test_only?,
          panoramic_flow_id: t.panoramic_flow_id,
          publication_context: t.publication_context,
          tags: Array(t.tags),
          total_assets: status_counts.values.sum,
          assets_by_status: status_counts
        }
      end

      { count: items.size, targets: items }
    end

    def reports(limit: 5)
      clamped = clamp_limit(limit, default: 5, max: 30)
      rows = DailyActivityReport.recent_first.limit(clamped).map do |r|
        {
          id: r.id,
          report_date: r.report_date&.iso8601,
          report_kind: r.report_kind,
          trigger: r.trigger,
          status: r.status,
          display_title: r.display_title,
          window_started_at: r.window_started_at&.iso8601,
          window_ended_at: r.window_ended_at&.iso8601,
          rate_limit_hit: r.rate_limit_hit?,
          rate_limit_hit_at: r.rate_limit_hit_at&.iso8601,
          published_count: r.published_assets.size,
          failure_count: r.failures.size,
          quota_activity: r.quota_activity,
          summary_markdown: r.summary_markdown
        }
      end

      { count: rows.size, reports: rows }
    end

    def health
      OperationsHealthService.snapshot
    rescue StandardError => e
      { error: "Health probe failed: #{e.message}" }
    end

    def capabilities
      version_path = Rails.root.join("VERSION")
      platform_version = File.exist?(version_path) ? File.read(version_path).strip : "unknown"
      public_url = PipelineConfigService.public_url

      {
        schema_version: "1.0.0",
        service: "media-pipeline",
        platform_version: platform_version,
        host: PipelineConfigService.host,
        port: PipelineConfigService.port,
        public_url: public_url,
        discovery: {
          cli: {
            dispatcher: "bin/mp",
            capabilities: "bin/mp-capabilities",
            datalake: "bin/mp-datalake",
            diagrams: "bin/mp-diagrams",
            export: "bin/mp-export",
            inquire: "bin/mp-inquire",
            pechakucha_pull: "bin/mp-pechakucha-pull",
            verify_proof: "bin/mp-verify-proof",
            mcp_stdio: "bin/mcp_server.rb"
          },
          mcp: {
            server_name: "media-pipeline",
            command: "ruby",
            args: ["bin/mcp_server.rb"],
            config_files: ["mcp.json", ".agents/mcp_config.json"],
            protocol_version: MediaPipelineMcpServer::PROTOCOL_VERSION,
            server_version: MediaPipelineMcpServer::SERVER_VERSION
          },
          http: {
            capabilities: "#{public_url}/api/capabilities",
            well_known: "#{public_url}/.well-known/media-pipeline-capabilities.json",
            status: "#{public_url}/api/status",
            datalake: "#{public_url}/api/datalake",
            drift: "#{public_url}/api/drift",
            plan: "#{public_url}/api/plan",
            taxonomy: "#{public_url}/api/taxonomy",
            youtube_requests: "#{public_url}/api/youtube_requests",
            reports: "#{public_url}/api/reports",
            search: "#{public_url}/api/search",
            ask: "#{public_url}/api/ask",
            graphql: "#{public_url}/graphql",
            live_stream_sse: "#{public_url}/live/stream",
            panoramic_atlas: "#{public_url}/panoramic/atlas",
            health: "#{public_url}/up"
          }
        },
        tenets: CORE_TENETS,
        stages: PipelineConfigService.stages,
        swimlanes: PipelineConfigService.swimlanes,
        playlist_sequence: PipelineConfigService.playlist_sequence,
        cli_commands: CLI_CAPABILITIES,
        mcp_tools: MediaPipelineMcpServer::TOOLS.map { |t| { name: t[:name], description: t[:description] } },
        mcp_resources: MediaPipelineMcpServer::RESOURCES.map { |r| { uri: r[:uri], name: r[:name], description: r[:description] } },
        mcp_prompts: MediaPipelineMcpServer::PROMPTS.map { |p| { name: p[:name], description: p[:description] } },
        context_docs: context_docs_catalog
      }
    end

    def context_docs_catalog
      allowed_context_docs.map do |key, absolute_path|
        {
          key: key,
          relative_path: Pathname.new(absolute_path).relative_path_from(Rails.root).to_s,
          size_bytes: File.size(absolute_path)
        }
      end.sort_by { |doc| doc[:key] }
    end

    def read_context_doc(key, max_chars: DEFAULT_DOC_MAX_CHARS)
      docs = allowed_context_docs
      path = docs[key.to_s]
      return nil unless path

      limit = clamp_limit(max_chars, default: DEFAULT_DOC_MAX_CHARS, max: 50_000)
      raw = File.read(path)
      truncated = raw.length > limit

      {
        key: key.to_s,
        relative_path: Pathname.new(path).relative_path_from(Rails.root).to_s,
        total_chars: raw.length,
        truncated: truncated,
        content: truncated ? "#{raw[0, limit]}\n\n[truncated at #{limit} chars]" : raw
      }
    end

    def datalake(limit: 20)
      clamped = clamp_limit(limit, default: 20, max: 100)
      videos_scope = YoutubeVideo.all
      last_synced = videos_scope.maximum(:synced_at)

      top_videos = YoutubeVideo.present_on_youtube.includes(media_asset: :media_target).by_views.limit(clamped).map do |v|
        {
          video_id: v.video_id,
          youtube_url: v.youtube_url,
          media_asset_id: v.media_asset_id,
          target_slug: v.media_asset&.media_target&.slug,
          title: v.title,
          privacy_status: v.privacy_status,
          view_count: v.view_count,
          like_count: v.like_count,
          comment_count: v.comment_count,
          duration_seconds: v.duration_seconds,
          published_at: v.published_at&.iso8601,
          synced_at: v.synced_at&.iso8601
        }
      end

      playlists = YoutubePlaylist.includes(:media_target).order(:playlist_id).map do |p|
        {
          playlist_id: p.playlist_id,
          target_slug: p.media_target&.slug,
          title: p.title,
          privacy_status: p.privacy_status,
          item_count: p.item_count,
          synced_at: p.synced_at&.iso8601
        }
      end

      {
        generated_at: Time.current.iso8601,
        read_only: true,
        api_units_used: 0,
        total_videos: videos_scope.count,
        linked_to_catalog: videos_scope.where.not(media_asset_id: nil).count,
        unlinked_orphans: videos_scope.unlinked.count,
        missing_on_youtube: videos_scope.missing_on_youtube.count,
        total_playlists: YoutubePlaylist.count,
        total_snapshots: YoutubeVideoSnapshot.count,
        last_synced_at: last_synced&.iso8601,
        by_privacy: videos_scope.group(:privacy_status).count,
        playlists: playlists,
        top_videos: top_videos
      }
    end

    def drift(target: nil, limit: 50)
      clamped = clamp_limit(limit, default: 50, max: 200)
      scope = YoutubeVideo.present_on_youtube.includes(media_asset: :media_target).where.not(media_asset_id: nil)
      if target.present?
        scope = scope.joins(media_asset: :media_target).where(media_targets: { slug: target.to_s })
      end

      drift_items = []
      scope.find_each do |yt|
        asset = yt.media_asset
        next unless asset

        fields = yt.drift_against_asset(asset)
        next if fields.empty?

        drift_items << {
          asset_id: asset.id,
          video_id: yt.video_id,
          target_slug: asset.media_target&.slug,
          fields: fields,
          local_title: asset.title,
          remote_title: yt.title,
          local_privacy: asset.privacy,
          remote_privacy: yt.privacy_status,
          synced_at: yt.synced_at&.iso8601
        }
      end

      orphan_videos = YoutubeVideo.present_on_youtube.unlinked.order(published_at: :desc, id: :desc).limit(clamped).map do |yt|
        {
          video_id: yt.video_id,
          youtube_url: yt.youtube_url,
          title: yt.title,
          privacy_status: yt.privacy_status,
          playlist_ids: yt.playlist_ids,
          view_count: yt.view_count
        }
      end

      cached_ids = YoutubeVideo.pluck(:video_id)
      local_published_scope = MediaAsset.where.not(video_id: [nil, ""])
      local_published_scope = local_published_scope.where.not(video_id: cached_ids) if cached_ids.any?

      {
        generated_at: Time.current.iso8601,
        read_only: true,
        api_units_used: 0,
        target: target.presence,
        drift_count: drift_items.size,
        orphan_youtube_count: YoutubeVideo.present_on_youtube.unlinked.count,
        uncached_local_count: local_published_scope.count,
        drift_items: drift_items.first(clamped),
        orphan_youtube_videos: orphan_videos
      }
    end

    def plan(include_captions: true, target: nil)
      YoutubePublishPlannerService.call(include_captions: include_captions, target: target)
    end

    def taxonomy
      YoutubePlaylistTaxonomyService.call
    end

    def episode_key_for(asset)
      sidecar = asset.respond_to?(:sidecar_data) && asset.sidecar_data.is_a?(Hash) ? asset.sidecar_data : {}
      explicit = sidecar["episode_key"] || sidecar["episode_id"]
      return explicit.to_s.strip if explicit.present?

      stem = File.basename(asset.filename.to_s, ".*").strip
      return nil if stem.empty?

      stem.sub(/-guide-\d{8}\z/, "")
    end

    private

    def clamp_limit(value, default:, max: MAX_LIST_LIMIT)
      n = value.to_i
      return default if n <= 0

      [n, max].min
    end

    def find_asset(identifier)
      str = identifier.to_s.strip
      return nil if str.blank?

      if str.match?(/\A\d+\z/)
        MediaAsset.includes(:media_target, :editorial_review).find_by(id: str.to_i)
      else
        MediaAsset.includes(:media_target, :editorial_review).find_by(video_id: str) ||
          MediaAsset.includes(:media_target, :editorial_review).find_by(filename: str)
      end
    end

    def summarize_video(asset)
      {
        id: asset.id,
        episode_key: episode_key_for(asset),
        filename: asset.filename,
        title: asset.title,
        status: asset.status,
        target_slug: asset.media_target&.slug,
        series_name: asset.media_target&.series_name,
        video_id: asset.video_id,
        youtube_url: youtube_url_for(asset.video_id),
        privacy: asset.privacy,
        youtube_playlist_id: asset.youtube_playlist_id,
        duration_seconds: asset.duration_seconds,
        has_transcript: asset.transcript_text.present?,
        editorial_review_decision: asset.editorial_review&.decision,
        published_at: asset.published_at&.iso8601,
        updated_at: asset.updated_at&.iso8601,
        error_message: asset.error_message
      }
    end

    def youtube_url_for(video_id)
      video_id.present? ? "https://youtu.be/#{video_id}" : nil
    end

    def active_workers
      return [] unless defined?(SolidQueue::Process)

      SolidQueue::Process.where(kind: "Worker").order(last_heartbeat_at: :desc).map do |worker|
        {
          id: worker.id,
          name: worker.name,
          queues: worker.metadata.to_h.fetch("queues", "").split(","),
          last_heartbeat_at: worker.last_heartbeat_at&.iso8601,
          alive: worker.last_heartbeat_at.present? && worker.last_heartbeat_at > 2.minutes.ago
        }
      end
    rescue StandardError
      []
    end

    def queue_paused?
      return false unless defined?(SolidQueue::Queue)

      PipelineConfigService.lane_queues.any? { |name| SolidQueue::Queue.find_by_name(name)&.paused? }
    rescue StandardError
      false
    end

    def enrich_quota(quota_hash)
      q = (quota_hash || {}).dup
      remaining = q[:remaining_units].to_i
      uploads_remaining = q[:video_insert_calls_remaining].to_i
      q[:quota_exhausted] = q[:in_cooldown] == true || remaining <= 0 || uploads_remaining <= 0
      q[:next_reset_at] = YoutubeQuotaService.next_reset_time.iso8601
      q[:reset_local_display] = PipelineConfigService.reset_local_display
      q
    end

    def lexical_asset_transcript_fallback(query, target_record:, limit:)
      pattern = "%#{ActiveRecord::Base.sanitize_sql_like(query.downcase)}%"
      scope = MediaAsset.includes(:media_target).where("LOWER(COALESCE(transcript_text, '')) LIKE ?", pattern)
      scope = scope.where(media_target_id: target_record.id) if target_record
      scope.order(updated_at: :desc).limit(limit).map do |asset|
        snippet = extract_snippet(asset.transcript_text.to_s, query)
        {
          chunk_id: nil,
          asset_id: asset.id,
          title: asset.title.presence || asset.filename,
          video_id: asset.video_id,
          series_name: asset.media_target&.series_name,
          start_seconds: nil,
          end_seconds: nil,
          content: snippet,
          score: 0.0,
          matches: [:transcript_substring],
          youtube_url: youtube_url_for(asset.video_id)
        }
      end
    end

    def extract_snippet(text, query)
      idx = text.downcase.index(query.downcase)
      return text[0, 320] unless idx

      start_idx = [idx - 120, 0].max
      text[start_idx, 320].to_s.strip
    end

    def allowed_context_docs
      docs = {}
      %w[README.md AGENTS.md GEMINI.md].each do |fname|
        full = Rails.root.join(fname).to_s
        docs[File.basename(fname, ".md").downcase] = full if File.file?(full)
      end

      Dir.glob(Rails.root.join("docs", "*.md").to_s).each do |full|
        key = File.basename(full, ".md").downcase
        docs[key] = full if File.file?(full)
      end

      Dir.glob(Rails.root.join("docs", "specs", "*.md").to_s).each do |full|
        key = "specs/#{File.basename(full, '.md').downcase}"
        docs[key] = full if File.file?(full)
      end

      docs
    end
  end
end
