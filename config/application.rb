require_relative "boot"

require "rails/all"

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

    # Please, add to the `ignore` list any other `lib` subdirectories that do
    # not contain `.rb` files, or that should not be reloaded or eager loaded.
    # Common ones are `templates`, `generators`, or `middleware`, for example.
    config.autoload_lib(ignore: %w[assets tasks])

    # Disable ANSI colorized logging for clean, legible plain-text logs
    config.colorize_logging = false

    # Lograge structured LTSV (Labeled Tab-Separated Values) logging with OTel correlation
    config.lograge.enabled = true
    config.lograge.support_action_cable = true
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
