# frozen_string_literal: true

require "opentelemetry/sdk"
require "opentelemetry/exporter/otlp"
require "opentelemetry/instrumentation/all"
require_relative "../../app/services/pipeline_config_service"

ENV["OTEL_EXPORTER_OTLP_ENDPOINT"] ||= PipelineConfigService.otel_endpoint
ENV["OTEL_SERVICE_NAME"] ||= "media-pipeline"

# Direct OTel logs to stderr at WARN level so CLI outputs and stdio remain pure
OpenTelemetry.logger = Logger.new($stderr, level: Logger::WARN)

configure_otel = lambda do
  OpenTelemetry::SDK.configure do |c|
    c.service_name = ENV["OTEL_SERVICE_NAME"]
    # Disable PG gem C-extension hook to avoid Ruby 4.0 / arm64 connect_start segfault;
    # ActiveRecord instrumentation provides comprehensive query tracing safely.
    c.use_all("OpenTelemetry::Instrumentation::PG" => { enabled: false })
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
