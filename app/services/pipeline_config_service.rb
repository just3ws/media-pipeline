# frozen_string_literal: true

require "yaml"

class PipelineConfigService
  CONFIG_PATH = File.expand_path("../../config/pipeline_stages.yml", __dir__)

  class << self
    def config
      @config ||= load_config
    end

    def reload!
      @config = load_config
    end

    def pipeline
      config["pipeline"] || {}
    end

    def storage
      config["storage"] || {}
    end

    def network
      config["network"] || {}
    end

    def daemons
      config["daemons"] || {}
    end

    def stages
      config["stages"] || []
    end

    def stage(key)
      stages.find { |s| s["key"] == key.to_s }
    end

    def swimlanes
      config["swimlanes"] || []
    end

    def quota
      config["quota"] || {}
    end

    def quota_costs
      quota["costs"] || { "video_upload" => 1600, "captions_upload" => 400, "playlist_insert" => 50 }
    end

    def daily_budget
      quota["daily_budget"] || 10_000
    end

    def env_val(key)
      val = ENV[key].to_s.strip
      val.empty? ? nil : val
    end

    def cooldown_state_file
      File.expand_path(env_val("MEDIA_PIPELINE_COOLDOWN_FILE") || quota["cooldown_state_file"] || "~/.local/state/just3ws/youtube_quota_cooldown.json")
    end

    def reset_timezone
      quota.dig("reset_window", "timezone") || "America/Los_Angeles"
    end

    def reset_local_display
      quota.dig("reset_window", "local_display") || "02:00 CT (00:00 PT)"
    end

    def working_directory
      default_root = defined?(Rails) && Rails.respond_to?(:root) && Rails.root ? Rails.root.to_s : File.expand_path("../..", __dir__)
      File.expand_path(env_val("MEDIA_PIPELINE_WORKDIR") || pipeline["working_directory"] || default_root)
    end

    def site_root
      File.expand_path(env_val("JUST3WS_SITE_ROOT") || pipeline["site_root"] || "~/github.com/just3ws/just3ws.github.io")
    end

    def concurrency_limit
      pipeline["concurrency_limit"] || 1
    end

    def concurrency_key
      pipeline["concurrency_key"] || "media_processing_wip_single"
    end

    def scan_concurrency_key
      pipeline["scan_concurrency_key"] || "scan_intake_queues_global"
    end

    def safety_floor_gb
      pipeline["safety_floor_gb"] || 10.0
    end

    def safety_floor_bytes
      (safety_floor_gb.to_f * 1024 * 1024 * 1024).to_i
    end

    def quarantine_settle_seconds
      (pipeline["quarantine_settle_seconds"] || 1800).to_i
    end

    def channel_dir
      storage["channel_dir"] || "whoistechcmty"
    end

    def local_root
      return File.expand_path(env_val("MEDIA_PIPELINE_ROOT")) if env_val("MEDIA_PIPELINE_ROOT")
      return Rails.root.join("tmp/test_media_pipeline").to_s if defined?(Rails) && Rails.respond_to?(:env) && Rails.env.test?

      File.expand_path(storage["local_root"] || "~/ai/media-pipeline")
    end

    def local_base
      File.join(local_root, channel_dir)
    end

    def cloud_root_pattern
      return env_val("MEDIA_PIPELINE_CLOUD_ROOT") if env_val("MEDIA_PIPELINE_CLOUD_ROOT")

      File.expand_path(storage["cloud_root_pattern"] || "~/Library/CloudStorage/GoogleDrive-*/My Drive/media-pipeline")
    end

    def cloud_base
      return nil if defined?(Rails) && Rails.respond_to?(:env) && Rails.env.test? && !env_val("MEDIA_PIPELINE_CLOUD_ROOT")

      match = Dir.glob(File.join(cloud_root_pattern, channel_dir)).first
      return nil unless match && Dir.exist?(match)

      # Skip if match resolves to the exact same realpath as local_base
      return nil if (File.realpath(match) == File.realpath(local_base) rescue false)

      Dir.children(match)
      match
    rescue Errno::EPERM, Errno::EACCES, Errno::ENOENT
      nil
    end

    def archive_base
      cloud_base || local_base
    end

    def intake_roots
      [local_base, cloud_base].compact.uniq
    end

    def staging_dir
      rel = storage["staging_dir"] || "tmp/staging"
      defined?(Rails) && Rails.respond_to?(:root) && Rails.root ? Rails.root.join(rel).to_s : File.expand_path(rel, working_directory)
    end

    def state_dir
      File.expand_path(env_val("MEDIA_PIPELINE_STATE_DIR") || storage["state_dir"] || "~/.local/state/just3ws")
    end

    def sidecars_dir
      File.expand_path(storage["sidecars_dir"] || File.join(state_dir, "sidecars"))
    end

    def corrupt_ledger
      File.expand_path(storage["corrupt_ledger"] || File.join(state_dir, "media_intake_corrupt.ltsv"))
    end

    def server_log
      File.expand_path(storage["server_log"] || File.join(state_dir, "media_pipeline_server.log"))
    end

    def targets_config
      File.expand_path(storage["targets_config"] || File.join(site_root, "_data/media_intake_targets.yml"))
    end

    def video_assets_path
      File.expand_path(storage["video_assets_path"] || File.join(site_root, "_data/video_assets.yml"))
    end

    def telemetry_path
      File.expand_path(storage["telemetry_path"] || File.join(site_root, "_data/youtube_pipeline_telemetry.json"))
    end

    def transcripts_dir
      File.expand_path(storage["transcripts_dir"] || File.join(site_root, "_data/transcripts"))
    end

    def credentials_paths
      configured = Array(storage["credentials_paths"]).map { |p| File.expand_path(p) }
      [env_val("YT_CREDENTIALS_PATH"), *configured].compact.uniq
    end

    def drive_credentials_paths
      configured = Array(storage["drive_credentials_paths"]).map { |p| File.expand_path(p) }
      [env_val("GOOGLE_DRIVE_CREDENTIALS_PATH"), env_val("YT_CREDENTIALS_PATH"), *configured].compact.uniq
    end

    def transcription_binaries
      Array(storage["transcription_binaries"]).map { |p| File.expand_path(p) }
    end

    def host
      env_val("MEDIA_PIPELINE_HOST") || network["host"] || "media-pipeline.localhost"
    end

    def public_url
      env_val("MEDIA_PIPELINE_PUBLIC_URL") || network["public_url"] || "https://#{host}"
    end

    def site_host
      env_val("JUST3WS_SITE_HOST") || network["site_host"] || "www.just3ws.localhost"
    end

    def site_url
      env_val("JUST3WS_SITE_URL") || network["site_url"] || "https://#{site_host}"
    end

    def bind_host
      env_val("BIND_HOST") || network["bind_host"] || "127.0.0.1"
    end

    def port
      (env_val("PORT") || network["port"] || 32_000).to_i
    end

    def internal_base_url
      env_val("MEDIA_PIPELINE_INTERNAL_URL") || network["internal_base_url"] || "http://#{bind_host}:#{port}"
    end

    def llm_port
      (env_val("LLM_PORT") || network["llm_port"] || 11_500).to_i
    end

    def llm_endpoint
      env_val("OLLAMA_API_BASE") || network["llm_endpoint"] || "http://#{bind_host}:#{llm_port}/v1"
    end

    def llm_health_url
      network["llm_health_url"] || "http://#{bind_host}:#{llm_port}/health"
    end

    def llm_model
      env_val("LLM_MODEL") || network["llm_model"] || "llama-3.1-8b"
    end

    def embed_port
      (env_val("EMBED_PORT") || network["embed_port"] || 11_501).to_i
    end

    def embed_endpoint
      env_val("EMBED_API_BASE") || network["embed_endpoint"] || "http://#{bind_host}:#{embed_port}/v1"
    end

    def embed_health_url
      network["embed_health_url"] || "http://#{bind_host}:#{embed_port}/health"
    end

    def embed_model
      env_val("EMBED_MODEL") || network["embed_model"] || "nomic-embed"
    end

    def postgres_host
      env_val("PGHOST") || network["postgres_host"] || "localhost"
    end

    def postgres_port
      (env_val("PGPORT") || network["postgres_port"] || 5432).to_i
    end

    def postgres_url
      network["postgres_url"] || "postgresql://#{postgres_host}:#{postgres_port}"
    end

    def otel_port
      (env_val("OTEL_PORT") || network["otel_port"] || 4318).to_i
    end

    def otel_endpoint
      env_val("OTEL_EXPORTER_OTLP_ENDPOINT") || network["otel_endpoint"] || "http://#{bind_host}:#{otel_port}"
    end

    def jaeger_url
      env_val("JAEGER_URL") || network["jaeger_url"] || "http://127.0.0.1:16686"
    end

    def openobserve_url
      env_val("OPENOBSERVE_URL") || network["openobserve_url"] || "http://127.0.0.1:5080"
    end

    def youtube_api_base
      network["youtube_api_base"] || "https://www.googleapis.com/youtube/v3"
    end

    def google_drive_api_base
      network["google_drive_api_base"] || "https://www.googleapis.com/drive/v3"
    end

    def load_config
      if File.exist?(CONFIG_PATH)
        YAML.load_file(CONFIG_PATH) || {}
      else
        {}
      end
    end
  end
end
