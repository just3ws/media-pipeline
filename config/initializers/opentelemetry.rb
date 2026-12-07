# frozen_string_literal: true

require "opentelemetry/sdk"
require "opentelemetry/exporter/otlp"
require "opentelemetry/instrumentation/all"
require "opentelemetry-metrics-sdk"
require "opentelemetry-exporter-otlp-metrics"
require "opentelemetry-logs-sdk"
require "opentelemetry-exporter-otlp-logs"
require_relative "../../app/services/pipeline_config_service"

if Rails.env.test?
  ENV["OTEL_TRACES_EXPORTER"] ||= "none"
  ENV["OTEL_METRICS_EXPORTER"] ||= "none"
  ENV["OTEL_LOGS_EXPORTER"] ||= "none"
else
  ENV["OTEL_EXPORTER_OTLP_ENDPOINT"] ||= PipelineConfigService.otel_endpoint
  ENV["OTEL_METRICS_EXPORTER"] ||= "otlp"
  ENV["OTEL_LOGS_EXPORTER"] ||= "otlp"
end
if ENV["OTEL_SERVICE_NAME"].blank? || ENV["OTEL_SERVICE_NAME"] == "zdots-shell"
  ENV["OTEL_SERVICE_NAME"] = "media-pipeline"
end

# Direct OTel logs to stderr at WARN level so CLI outputs and stdio remain pure
OpenTelemetry.logger = Logger.new($stderr, level: Logger::WARN)

configure_otel = lambda do
  OpenTelemetry::SDK.configure do |c|
    c.service_name = ENV["OTEL_SERVICE_NAME"]
    # Disable PG gem C-extension hook to avoid Ruby 4.0 / arm64 connect_start segfault;
    # ActiveRecord instrumentation provides comprehensive query tracing safely.
    c.use_all(
      "OpenTelemetry::Instrumentation::PG" => { enabled: false },
      "OpenTelemetry::Instrumentation::Rack" => { untraced_endpoints: ["/up"] }
    )
  end
rescue StandardError => e
  Rails.logger.warn "[OTel] Failed to initialize: #{e.message}"
end

configure_otel.call

# MacOS Fork Safety: Reset batch processor mutexes when Solid Queue forks workers
if defined?(SolidQueue)
  [SolidQueue::Worker, SolidQueue::Dispatcher, SolidQueue::Scheduler].each do |klass|
    klass.on_start { configure_otel.call }
  end
end

# Emit native OTLP log records for HTTP requests (excluding /up healthchecks)
ActiveSupport::Notifications.subscribe("process_action.action_controller") do |*args|
  event = ActiveSupport::Notifications::Event.new(*args)
  path = event.payload[:path].to_s
  next if path == "/up"

  status = event.payload[:status].to_i
  severity = status >= 500 ? "ERROR" : (status >= 400 ? "WARN" : "INFO")
  OtelMetricsService.emit_log(
    severity: severity,
    body: "#{event.payload[:method]} #{path} -> #{status} (#{event.duration.round(1)}ms)",
    attributes: {
      "http.request.method" => event.payload[:method].to_s,
      "url.path" => path,
      "http.response.status_code" => status,
      "duration_ms" => event.duration.round(2)
    }
  )
end unless Rails.env.test?
