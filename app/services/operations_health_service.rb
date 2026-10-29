# frozen_string_literal: true

require "net/http"

class OperationsHealthService
  class << self
    def snapshot
      {
        host: host_metrics,
        daemons: daemon_statuses,
        queue: queue_metrics,
        throughput: throughput_metrics,
        quota: quota_metrics
      }
    end

    def host_metrics
      rss_kb = `ps -o rss= -p #{Process.pid} 2>/dev/null`.to_i
      df_output = `df -h #{Rails.root} 2>/dev/null`.lines[1]&.split || []

      {
        ruby_version: RUBY_VERSION,
        rails_version: Rails.version,
        pid: Process.pid,
        memory_rss_mb: (rss_kb / 1024.0).round(1),
        disk_total: df_output[1] || "n/a",
        disk_used: df_output[2] || "n/a",
        disk_avail: df_output[3] || "n/a",
        disk_pct: df_output[4] || "n/a"
      }
    end

    def daemon_statuses
      daemons_cfg = PipelineConfigService.daemons
      [
        {
          name: "Media Pipeline Web & Conveyor",
          daemon: daemons_cfg["pipeline"] || "com.just3ws.media-pipeline",
          port: PipelineConfigService.port,
          status: probe_http("#{PipelineConfigService.internal_base_url}/up", expected_code: 200),
          url: PipelineConfigService.public_url
        },
        {
          name: "Local LLaMA 3.1 8B Inference",
          daemon: daemons_cfg["llm"] || "com.zdots.llama-server",
          port: PipelineConfigService.llm_port,
          status: probe_http(PipelineConfigService.llm_health_url, expected_code: 200),
          url: "http://#{PipelineConfigService.bind_host}:#{PipelineConfigService.llm_port}"
        },
        {
          name: "Local Nomic 768d Vector Embeddings",
          daemon: daemons_cfg["embed"] || "com.zdots.llama-embed",
          port: PipelineConfigService.embed_port,
          status: probe_http(PipelineConfigService.embed_health_url, expected_code: 200),
          url: "http://#{PipelineConfigService.bind_host}:#{PipelineConfigService.embed_port}"
        },
        {
          name: "PostgreSQL 18 & pgvector",
          daemon: daemons_cfg["postgres"] || "homebrew.mxcl.postgresql@18",
          port: PipelineConfigService.postgres_port,
          status: probe_postgres,
          url: PipelineConfigService.postgres_url
        },
        {
          name: "OpenTelemetry OTLP Collector",
          daemon: daemons_cfg["otel"] || "otel-collector",
          port: PipelineConfigService.otel_port,
          status: probe_http(PipelineConfigService.otel_endpoint, expected_code: 404),
          url: PipelineConfigService.otel_endpoint
        }
      ]
    end

    def queue_metrics
      queues = if defined?(SolidQueue::Queue)
        SolidQueue::Queue.all.to_h { |q| [q.name, q.size] }
      else
        {}
      end

      is_paused = begin
        PipelineConfigService.lane_queues.any? { |name| SolidQueue::Queue.find_by(name: name)&.paused? }
      rescue StandardError
        false
      end

      {
        processes: defined?(SolidQueue::Process) ? SolidQueue::Process.count : 0,
        queues: queues,
        failed_count: defined?(SolidQueue::FailedExecution) ? SolidQueue::FailedExecution.count : 0,
        ready_count: defined?(SolidQueue::ReadyExecution) ? SolidQueue::ReadyExecution.count : 0,
        claimed_count: defined?(SolidQueue::ClaimedExecution) ? SolidQueue::ClaimedExecution.count : 0,
        paused: is_paused
      }
    end

    def throughput_metrics
      total_bytes = MediaAsset.sum(:file_size_bytes)
      total_gb = (total_bytes / 1024.0 / 1024.0 / 1024.0).round(2)
      processed_count = MediaAsset.where(status: :processed).count
      failed_count = MediaAsset.where(status: :failed).count
      blocked_count = MediaAsset.where(status: :blocked).count
      processing_count = MediaAsset.where(status: [:processing, :enriching]).count
      enriched_count = MediaAsset.where(status: :enriched).count
      publishing_count = MediaAsset.where(status: [:publishing, :uploaded]).count
      pending_count = MediaAsset.where(status: :pending).count

      daily_processed = MediaAsset.where(status: :processed)
                                  .where("updated_at >= ?", 14.days.ago)
                                  .group("DATE(updated_at)")
                                  .count
                                  .transform_keys { |k| k.to_s }

      {
        total_assets: MediaAsset.count,
        processed_count: processed_count,
        pending_count: pending_count,
        processing_count: processing_count,
        enriched_count: enriched_count,
        publishing_count: publishing_count,
        failed_count: failed_count,
        blocked_count: blocked_count,
        total_gb_processed: total_gb,
        total_chunks: MediaAssetChunk.count,
        total_vectors: MediaAsset.where.not(embedding: nil).count,
        daily_processed: daily_processed
      }
    end

    def quota_metrics
      budget = begin
        YoutubeQuotaService.budget_status
      rescue StandardError
        { used: 0, limit: 10000, remaining: 10000 }
      end

      in_cooldown = begin
        YoutubeQuotaService.in_cooldown?
      rescue StandardError
        false
      end

      resets_str = begin
        YoutubeQuotaService.next_reset_time.strftime("%I:%M %p %Z")
      rescue StandardError
        "Midnight PT"
      end

      {
        used: budget[:used] || 0,
        limit: budget[:limit] || 10000,
        remaining: budget[:remaining] || 10000,
        pct: (((budget[:used] || 0).to_f / 10000.0) * 100).round(1),
        in_cooldown: in_cooldown,
        resets_at: resets_str
      }
    end

    private

    def probe_http(url, expected_code: 200)
      uri = URI(url)
      http = Net::HTTP.new(uri.host, uri.port)
      http.open_timeout = 0.5
      http.read_timeout = 0.5
      res = http.request(Net::HTTP::Get.new(uri.request_uri))
      if res.code.to_i == expected_code || (expected_code == 404 && [200, 404, 405].include?(res.code.to_i))
        { state: "healthy", message: "#{res.code} OK", latency_ms: 1 }
      else
        { state: "degraded", message: "HTTP #{res.code}", latency_ms: 1 }
      end
    rescue StandardError => e
      { state: "offline", message: e.message.truncate(40), latency_ms: 0 }
    end

    def probe_postgres
      ok = ActiveRecord::Base.connection_pool.with_connection do |c|
        c.execute("SELECT 1").cmd_tuples == 1
      end
      if ok
        pool_size = ActiveRecord::Base.connection_pool.size
        stat_conn = ActiveRecord::Base.connection_pool.stat[:connections] rescue 1
        { state: "healthy", message: "PostgreSQL 18 (#{stat_conn}/#{pool_size} pool)", latency_ms: 1 }
      else
        { state: "offline", message: "Connection failed", latency_ms: 0 }
      end
    rescue StandardError => e
      { state: "offline", message: e.message.truncate(40), latency_ms: 0 }
    end
  end
end
