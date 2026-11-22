# frozen_string_literal: true

require "json"
require "net/http"
require "uri"

class CanonicalTranscriptionStatusService
  def self.fetch(source_id)
    return { "state" => "not_applicable" } unless source_id.to_s.match?(/\A[A-Za-z0-9_-]{11}\z/)

    host = PipelineConfigService.context_engine_host
    port = PipelineConfigService.context_engine_port
    uri = URI::HTTP.build(
      host: host,
      port: port,
      path: "/api/v1/transcriptions/source/#{source_id}"
    )
    request = Net::HTTP::Get.new(uri)
    token = PipelineConfigService.context_engine_bearer_token
    request["Authorization"] = "Bearer #{token}" if token.present?
    request["Accept"] = "application/json"

    response = Net::HTTP.start(
      uri.host,
      uri.port,
      nil,
      open_timeout: 0.4,
      read_timeout: 0.8
    ) { |http| http.request(request) }

    case response.code.to_i
    when 200
      payload = JSON.parse(response.body)
      { "state" => "available", "source" => payload["source"], "stages" => Array(payload["stages"]),
        "panoramic_correlations" => Array(payload.dig("source", "panoramic_correlations")) }
    when 404
      { "state" => "not_found" }
    when 401
      { "state" => "unauthorized" }
    else
      { "state" => "unavailable" }
    end
  rescue StandardError
    { "state" => "unavailable" }
  end

  def self.calibration(workflow_id:, flow_id:, run_class: "operational", since: nil)
    host = PipelineConfigService.context_engine_host
    port = PipelineConfigService.context_engine_port
    query = { workflow_id: workflow_id, flow_id: flow_id, run_class: run_class }
    query[:since] = since.iso8601 if since.present?
    uri = URI::HTTP.build(host: host, port: port, path: "/api/v1/panoramic/observations", query: URI.encode_www_form(query))
    request = Net::HTTP::Get.new(uri)
    token = PipelineConfigService.context_engine_bearer_token
    request["Authorization"] = "Bearer #{token}" if token.present?
    request["Accept"] = "application/json"
    response = Net::HTTP.start(uri.host, uri.port, nil, open_timeout: 0.4, read_timeout: 0.8) { |http| http.request(request) }
    return { "state" => "unauthorized" } if response.code.to_i == 401
    return { "state" => "unavailable" } unless response.code.to_i == 200

    JSON.parse(response.body).merge("state" => "available")
  rescue StandardError
    { "state" => "unavailable" }
  end
end
