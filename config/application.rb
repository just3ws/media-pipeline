require_relative "boot"

require "rails"
require "active_model/railtie"
require "active_job/railtie"
require "active_record/railtie"
require "action_controller/railtie"
require "action_view/railtie"

# Prioritize keg-only ffmpeg-full ahead of core Homebrew ffmpeg/ffprobe across
# all media-pipeline jobs, container probes, and ztranscribe subprocesses.
%w[/opt/homebrew/opt/ffmpeg-full/bin /usr/local/opt/ffmpeg-full/bin].each do |ff_bin|
  next unless File.directory?(ff_bin)

  path_entries = ENV.fetch("PATH", "").split(File::PATH_SEPARATOR)
  ENV["PATH"] = ([ff_bin] + (path_entries - [ff_bin])).join(File::PATH_SEPARATOR)
  break
end

# Resolve the sibling site's public-surface scanner for Rails jobs and CLI
# runners. An explicit operator setting wins; a missing file still fails closed.
require_relative "../app/services/pipeline_config_service"
ENV["JUST3WS_PUBLIC_SURFACE_SCANNER"] ||= File.join(PipelineConfigService.site_root, "bin/audit_public_surface.rb")

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module MediaPipeline
  class Application < Rails::Application
    config.active_record.query_log_tags_enabled = true
    config.active_record.query_log_tags = [
      # Rails query log tags:
      :application, :controller, :action, :job,
      # GraphQL-Ruby query log tags:
      current_graphql_operation: -> { GraphQL::Current.operation_name },
      current_graphql_field: -> { GraphQL::Current.field&.path },
      current_dataloader_source: -> { GraphQL::Current.dataloader_source_class }
    ]
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 8.1

    # Solid Queue separate connection pool and backing database
    config.solid_queue.connects_to = { database: { writing: :queue } }
    # Recurring wall-clock schedules (backup, retention, daily report) use the
    # operator's documented Central time rather than Rails' UTC default.
    config.solid_queue.time_zone = "America/Chicago"

    # Please, add to the `ignore` list any other `lib` subdirectories that do
    # not contain `.rb` files, or that should not be reloaded or eager loaded.
    # Common ones are `templates`, `generators`, or `middleware`, for example.
    config.autoload_lib(ignore: %w[assets tasks])

    # Disable ANSI colorized logging for clean, legible plain-text logs
    config.colorize_logging = false

    # Lograge structured LTSV (Labeled Tab-Separated Values) logging with OTel correlation
    config.lograge.enabled = true
    config.lograge.formatter = Lograge::Formatters::LTSV.new
    config.lograge.custom_options = lambda do |event|
      span = OpenTelemetry::Trace.current_span
      trace_context = if span&.context&.valid?
                        {
                          trace_id: span.context.hex_trace_id,
                          span_id: span.context.hex_span_id
                        }
      else
                        {}
      end

      {
        type: "request",
        time: Time.now.utc.iso8601,
        remote_ip: event.payload[:remote_ip],
        user_agent: event.payload[:user_agent]
      }.merge(trace_context)
    end
  end
end
