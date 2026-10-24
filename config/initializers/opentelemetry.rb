# frozen_string_literal: true

require "opentelemetry/sdk"
require "opentelemetry/exporter/otlp"
require "opentelemetry/instrumentation/all"

ENV["OTEL_EXPORTER_OTLP_ENDPOINT"] ||= "http://127.0.0.1:4318"
ENV["OTEL_SERVICE_NAME"] ||= "media-pipeline"

# Direct OTel logs to stderr at WARN level so CLI outputs and stdio remain pure
OpenTelemetry.logger = Logger.new($stderr, level: Logger::WARN)

configure_otel = lambda do
  OpenTelemetry::SDK.configure do |c|
    c.service_name = ENV["OTEL_SERVICE_NAME"]
    c.use_all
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
