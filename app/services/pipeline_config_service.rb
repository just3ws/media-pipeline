# frozen_string_literal: true

require "yaml"

class PipelineConfigService
  CONFIG_PATH = File.expand_path("../../config/pipeline_stages.yml", __dir__)
  REQUIRED_QUEUES = %w[staged hydrating pending processing enriched processed failed corrupt blocked].freeze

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

    def transcription_profile
      selected = pipeline["transcription_profile"].to_s
      %w[max-accuracy standard light].include?(selected) ? selected : "max-accuracy"
    end

    def profanity_filter
      config["profanity_filter"] || {}
    end

    def storage
      config["storage"] || {}
    end

    def network
      config["network"] || {}
    end

    def episode_llm
      config["episode_llm"] || {}
    end

    def episode_llm_backend
      (env_val("EPISODE_LLM_BACKEND") || episode_llm["backend"] || "loopback_local").downcase
    end

    def episode_codex_bin
      env_val("CODEX_BIN") || episode_llm["codex_bin"] || "/opt/homebrew/bin/codex"
    end

    def episode_codex_timeout
      (env_val("EPISODE_CODEX_TIMEOUT") || episode_llm["codex_timeout_seconds"] || 300).to_i
    end

    def episode_codex_model
      env_val("EPISODE_CODEX_MODEL") || episode_llm["codex_model"]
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

    def scheduling
      config["scheduling"] || {}
    end

    def playlist_sequence
      configured = Array(scheduling["playlist_sequence"]).map(&:to_s).reject(&:empty?)
      configured.presence || %w[
        studio-workbench
        the-sound-above
        errata
        phalanx-duel
        marginalia
        ramblin-amblin
      ]
    end

    def quota
      config["quota"] || {}
    end

    def quota_costs
      quota["costs"] || {
        "video_upload" => 1,
        "captions_upload" => 400,
        "playlist_insert" => 50,
        "playlist_lookup" => 1,
        "playlist_update" => 50,
        "video_update" => 50,
        "channel_lookup" => 1,
        "video_lookup" => 1,
        "video_batch_lookup" => 1,
        "playlist_list" => 1,
        "playlist_items_lookup" => 1
      }
    end

    def daily_video_upload_limit
      (quota["daily_video_upload_limit"] || 100).to_i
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

    def operator_timezone
      env_val("OPERATOR_TIMEZONE") || "America/Chicago"
    end

    def drift_batch_limit
      val = env_val("DRIFT_BATCH_LIMIT").to_i
      val.positive? ? val : 20
    end

    def drift_min_quota_reserve
      val = env_val("DRIFT_MIN_QUOTA_RESERVE").to_i
      val.positive? ? val : 3_000
    end

    def clip_publish_delay_hours
      val = env_val("CLIP_MONTAGE_PUBLISH_DELAY_HOURS").to_f
      val.positive? ? val : 6.0
    end

    def working_directory
      default_root = defined?(Rails) && Rails.respond_to?(:root) && Rails.root ? Rails.root.to_s : File.expand_path("../..", __dir__)
      File.expand_path(env_val("MEDIA_PIPELINE_WORKDIR") || pipeline["working_directory"] || default_root)
    end

    def site_root
      File.expand_path(env_val("JUST3WS_SITE_ROOT") || pipeline["site_root"] || "~/github.com/just3ws/just3ws.github.io")
    end

    def site_build_root
      File.expand_path(storage["site_build_root"] || File.join(site_root, "_site"))
    end

    def public_surface_scanner_path
      return env_val("JUST3WS_PUBLIC_SURFACE_SCANNER") if ENV.key?("JUST3WS_PUBLIC_SURFACE_SCANNER")
      return nil if defined?(Rails) && Rails.respond_to?(:env) && Rails.env.test?

      File.expand_path(storage["public_surface_scanner_path"] || File.join(site_root, "bin/audit_public_surface.rb"))
    end

    def dry_run?
      env_val("PIPELINE_DRY_RUN") == "true"
    end

    def ffmpeg_bin
      resolve_media_binary("FFMPEG_BIN", "ffmpeg")
    end

    def ffprobe_bin
      resolve_media_binary("FFPROBE_BIN", "ffprobe")
    end

    def resolve_media_binary(env_key, binary_name)
      explicit = env_val(env_key)
      return explicit if explicit

      [
        "/opt/homebrew/opt/ffmpeg-full/bin/#{binary_name}",
        "/usr/local/opt/ffmpeg-full/bin/#{binary_name}"
      ].find { |path| File.executable?(path) } || binary_name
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

    # Enrich lane (local, quota-free). Keeps the historical queue name so pause/resume
    # controls and in-flight jobs remain compatible.
    def enrich_queue
      pipeline["enrich_queue"] || "media_processing"
    end

    def hydrate_queue
      pipeline["hydrate_queue"] || "media_hydrate"
    end

    def hydrate_concurrency_key
      pipeline["hydrate_concurrency_key"] || "media_hydrate_wip_single"
    end

    # Publish lane (YouTube, quota-gated).
    def publish_queue
      pipeline["publish_queue"] || "media_publish"
    end

    def publish_concurrency_key
      pipeline["publish_concurrency_key"] || "media_publish_wip_single"
    end

    def lane_queues
      [hydrate_queue, enrich_queue, publish_queue]
    end

    def quota_ledger_file
      File.expand_path(env_val("MEDIA_PIPELINE_QUOTA_LEDGER") || quota["ledger_file"] || "~/.local/state/just3ws/youtube_quota_ledger.json")
    end

    # Reserve for a full publish plus a possible post-upload title correction.
    def publish_unit_cost
      costs = quota_costs
      %w[captions_upload playlist_insert playlist_lookup video_update].sum { |k| costs[k].to_i }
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
      storage["channel_dir"] || "just3ws-mike"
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

      File.expand_path(storage["cloud_root_pattern"] || "~/Library/CloudStorage/GoogleDrive-*/My Drive/ai/media-pipeline")
    end

    def cloud_root_patterns
      return [cloud_root_pattern] if env_val("MEDIA_PIPELINE_CLOUD_ROOT")

      [
        cloud_root_pattern,
        File.expand_path("~/Library/CloudStorage/GoogleDrive-*/My Drive/ai/media-pipeline")
      ].compact.uniq
    end

    def cloud_bases
      return [] if defined?(Rails) && Rails.respond_to?(:env) && Rails.env.test? && !env_val("MEDIA_PIPELINE_CLOUD_ROOT")

      cloud_root_patterns.flat_map do |pat|
        Dir.glob(File.join(pat, channel_dir))
      end.uniq.select do |match|
        next false unless match && Dir.exist?(match)
        next File.symlink?(local_root) if File.identical?(match, local_base)

        begin
          Dir.children(match)
          true
        rescue Errno::EPERM, Errno::EACCES, Errno::ENOENT
          false
        end
      end
    end

    def cloud_base
      cloud_bases.first
    end

    def archive_base
      cloud_base || local_base
    end

    def intake_roots
      ([local_base] + cloud_bases).compact.uniq
    end

    def unique_intake_roots
      intake_roots.uniq do |root|
        File.realpath(root)
      rescue Errno::ENOENT, Errno::EACCES, Errno::EPERM
        File.expand_path(root.to_s)
      end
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

    def youtube_request_log
      return Rails.root.join("tmp/test_youtube_requests.jsonl").to_s if defined?(Rails) && Rails.respond_to?(:env) && Rails.env.test?

      File.expand_path(env_val("MEDIA_PIPELINE_YOUTUBE_REQUEST_LOG") || storage["youtube_request_log"] || File.join(state_dir, "youtube_requests.jsonl"))
    end

    def daily_reports_dir
      return Rails.root.join("tmp/test_daily_reports").to_s if defined?(Rails) && Rails.respond_to?(:env) && Rails.env.test?

      File.expand_path(env_val("MEDIA_PIPELINE_DAILY_REPORTS_DIR") || storage["daily_reports_dir"] || File.join(state_dir, "daily_reports"))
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

    def dehum_root
      File.expand_path(env_val("DEHUM_ROOT") || storage["dehum_root"] || "~/github.com/just3ws/dehum")
    end

    def dehum_archive_dir
      File.expand_path(env_val("DEHUM_ARCHIVE_DIR") || storage["dehum_archive_dir"] || "~/ai/dehum")
    end

    def dehum_binaries
      Array(storage["dehum_binaries"] || [File.join(dehum_root, "fix_video.sh")]).map { |p| File.expand_path(p) }
    end

    def dehum_binary
      dehum_binaries.find { |p| File.exist?(p) && File.executable?(p) }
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

    def context_engine_host
      env_val("CONTEXT_ENGINE_HOST") || network["context_engine_host"] || bind_host
    end

    def context_engine_port
      (env_val("CONTEXT_ENGINE_PORT") || network["context_engine_port"] || 7010).to_i
    end

    def context_engine_url
      "http://#{context_engine_host}:#{context_engine_port}"
    end

    def context_engine_bearer_token
      env_val("CONTEXT_ENGINE_BEARER_TOKEN") || ""
    end

    def apfel_chat_url
      env_val("APFEL_CHAT_COMPLETIONS_URL") || network["apfel_chat_url"] || "http://#{bind_host}:11434/v1/chat/completions"
    end

    def youtube_api_base
      network["youtube_api_base"] || "https://www.googleapis.com/youtube/v3"
    end

    def google_drive_api_base
      network["google_drive_api_base"] || "https://www.googleapis.com/drive/v3"
    end

    # NIST SP 800-53 (CM-2, CM-3, CM-6, CM-7) & SP 800-128 Configuration Validation:
    # Verifies baseline schema integrity, path anchoring (preventing unanchored root/HOME deletions),
    # loopback network containment, unprivileged port ranges, and concurrency/disk safety bounds.
    def validate!
      errors = []

      # 1. CM-6 Path Containment & Anchor Validation
      anchored_paths = {
        "pipeline.working_directory" => working_directory,
        "pipeline.site_root" => site_root,
        "storage.local_root" => local_root,
        "storage.local_base" => local_base,
        "storage.state_dir" => state_dir,
        "storage.sidecars_dir" => sidecars_dir,
        "storage.corrupt_ledger" => corrupt_ledger,
        "storage.server_log" => server_log,
        "storage.dehum_root" => dehum_root,
        "storage.dehum_archive_dir" => dehum_archive_dir
      }

      anchored_paths.each do |key, resolved_path|
        unless safe_anchored_path?(resolved_path)
          errors << "Unsafe or unanchored path for #{key}: #{resolved_path.inspect}"
        end
      end

      # 2. CM-6 & CM-7 Network Loopback & Unprivileged Port Range Validation
      allowed_bind_hosts = %w[127.0.0.1 localhost ::1]
      unless allowed_bind_hosts.include?(bind_host)
        errors << "network.bind_host must be a loopback address (#{allowed_bind_hosts.join(', ')}), got: #{bind_host.inspect}"
      end

      ports = {
        "network.port" => port,
        "network.llm_port" => llm_port,
        "network.embed_port" => embed_port,
        "network.postgres_port" => postgres_port,
        "network.otel_port" => otel_port
      }

      ports.each do |key, p|
        unless p.is_a?(Integer) && p.between?(1024, 65_535)
          errors << "#{key} must be an unprivileged TCP port in 1024..65535, got: #{p.inspect}"
        end
      end

      # 3. CM-6 Resource & Concurrency Invariants
      unless concurrency_limit.is_a?(Integer) && concurrency_limit.between?(1, 2)
        errors << "pipeline.concurrency_limit must be between 1 and 2, got: #{concurrency_limit.inspect}"
      end

      unless safety_floor_gb.to_f >= 5.0
        errors << "pipeline.safety_floor_gb must be >= 5.0 GB, got: #{safety_floor_gb.inspect}"
      end

      unless daily_budget.is_a?(Integer) && daily_budget.positive?
        errors << "quota.daily_budget must be a positive integer, got: #{daily_budget.inspect}"
      end

      # 4. CM-6 Lane Partition Invariants
      if [concurrency_key, publish_concurrency_key].include?(hydrate_concurrency_key)
        errors << "pipeline.hydrate_concurrency_key must differ from enrich and publish keys, got: #{hydrate_concurrency_key.inspect}"
      end

      unless lane_queues.uniq.size == 3
        errors << "pipeline hydrate, enrich, and publish queues must be distinct, got: #{lane_queues.inspect}"
      end

      unless publish_unit_cost.positive? && publish_unit_cost <= daily_budget.to_i
        errors << "quota costs for non-upload endpoints must sum to a positive publish cost within quota.daily_budget, got: #{publish_unit_cost.inspect}"
      end
      errors << "quota.daily_video_upload_limit must be positive" unless daily_video_upload_limit.positive?

      # 5. Storage Hierarchy & Lifecycle Queue Conventions
      unless channel_dir.to_s.strip == "just3ws-mike"
        errors << "storage.channel_dir must strictly be 'just3ws-mike', got: #{channel_dir.inspect}"
      end

      unless cloud_root_pattern.to_s.include?("ai/media-pipeline")
        errors << "storage.cloud_root_pattern must target the ai/ namespace (e.g. '.../My Drive/ai/media-pipeline'), got: #{cloud_root_pattern.inspect}"
      end

      if errors.any?
        raise ArgumentError, "NIST CM Configuration Validation Failed:\n  - #{errors.join("\n  - ")}"
      end

      true
    end

    def storage_conventions_report
      target_slugs = (defined?(MediaTarget) ? MediaTarget.pluck(:slug) : []).presence || %w[the-sound-above errata ramblin-amblin phalanx-duel marginalia studio-workbench]
      local_results = {}
      cloud_results = {}

      target_slugs.each do |slug|
        local_results[slug] = REQUIRED_QUEUES.each_with_object({}) do |q, h|
          h[q] = (Dir.exist?(File.join(local_base, slug, q)) rescue false)
        end

        if cloud_base
          cloud_results[slug] = REQUIRED_QUEUES.each_with_object({}) do |q, h|
            h[q] = (Dir.exist?(File.join(cloud_base, slug, q)) rescue false)
          end
        end
      end

      {
        valid: local_results.values.all? { |qs| qs["staged"] && qs["pending"] },
        channel_dir: channel_dir,
        local_base: local_base,
        cloud_base: cloud_base,
        cloud_bases: cloud_bases,
        targets: target_slugs,
        queues: REQUIRED_QUEUES,
        local_targets: local_results,
        cloud_targets: cloud_results
      }
    end

    def safe_anchored_path?(resolved_path)
      return false if resolved_path.nil?

      clean = resolved_path.to_s.strip
      return false if clean.empty? || !clean.start_with?("/")

      home = File.expand_path("~")
      forbidden_exact = ["/", "/System", "/etc", "/usr", "/bin", "/sbin", "/var", "/tmp", home]
      return false if forbidden_exact.include?(clean.chomp("/"))

      # Must be anchored under $HOME/ or /tmp/ or /var/folders/ (macOS test tmpdirs)
      clean.start_with?("#{home}/", "/tmp/", "/private/tmp/", "/var/folders/", "/private/var/folders/")
    end

    # NIST CM-8 Effective Configuration & Provenance Inventory
    def audit_report
      {
        valid: (validate! rescue false),
        controls: %w[CM-2 CM-3 CM-6 CM-7 CM-8],
        effective: {
          working_directory: { value: working_directory, source: env_val("MEDIA_PIPELINE_WORKDIR") ? "env" : "baseline_yaml" },
          site_root: { value: site_root, source: env_val("JUST3WS_SITE_ROOT") ? "env" : "baseline_yaml" },
          local_root: { value: local_root, source: env_val("MEDIA_PIPELINE_ROOT") ? "env" : "baseline_yaml" },
          cloud_root_pattern: { value: cloud_root_pattern, source: env_val("MEDIA_PIPELINE_CLOUD_ROOT") ? "env" : "baseline_yaml" },
          state_dir: { value: state_dir, source: env_val("MEDIA_PIPELINE_STATE_DIR") ? "env" : "baseline_yaml" },
          dehum_root: { value: dehum_root, source: env_val("DEHUM_ROOT") ? "env" : "baseline_yaml" },
          dehum_archive_dir: { value: dehum_archive_dir, source: env_val("DEHUM_ARCHIVE_DIR") ? "env" : "baseline_yaml" },
          bind_host: { value: bind_host, source: env_val("BIND_HOST") ? "env" : "baseline_yaml" },
          port: { value: port, source: env_val("PORT") ? "env" : "baseline_yaml" },
          llm_port: { value: llm_port, source: env_val("LLM_PORT") ? "env" : "baseline_yaml" },
          embed_port: { value: embed_port, source: env_val("EMBED_PORT") ? "env" : "baseline_yaml" },
          postgres_port: { value: postgres_port, source: env_val("PGPORT") ? "env" : "baseline_yaml" },
          otel_port: { value: otel_port, source: env_val("OTEL_PORT") ? "env" : "baseline_yaml" },
          context_engine_port: { value: context_engine_port, source: env_val("CONTEXT_ENGINE_PORT") ? "env" : "baseline_yaml" },
          ffmpeg_bin: { value: ffmpeg_bin, source: env_val("FFMPEG_BIN") ? "env" : "resolved_binary" },
          ffprobe_bin: { value: ffprobe_bin, source: env_val("FFPROBE_BIN") ? "env" : "resolved_binary" },
          public_surface_scanner_path: { value: public_surface_scanner_path, source: env_val("JUST3WS_PUBLIC_SURFACE_SCANNER") ? "env" : "baseline_yaml" }
        }
      }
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
