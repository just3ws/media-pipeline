# frozen_string_literal: true

require "opentelemetry/sdk"
require "opentelemetry/exporter/otlp"
require "opentelemetry/instrumentation/all"

# Default to the local zdots opentelemetry-collector HTTP receiver if not set
ENV["OTEL_EXPORTER_OTLP_ENDPOINT"] ||= "http://127.0.0.1:4318"
ENV["OTEL_SERVICE_NAME"] ||= "media-pipeline"

OpenTelemetry::SDK.configure do |c|
  c.service_name = ENV["OTEL_SERVICE_NAME"]
  c.use_all
end
