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
      fetch_from_engine(source_id) || { "state" => "unavailable" }
    end
  rescue StandardError
    fetch_from_engine(source_id) || { "state" => "unavailable" }
  end

  def self.fetch_from_engine(source_id)
    return nil unless defined?(Ztranscribe::MediaSource)
    return nil unless Ztranscribe::Record.connection.data_source_exists?("media_sources")

    source = Ztranscribe::MediaSource.includes(:pipeline_runs, :panoramic_correlations)
                                     .where(source_id: source_id)
                                     .order(created_at: :desc)
                                     .first
    return { "state" => "not_found" } unless source

    runs = source.pipeline_runs.select { |run| run.chunk_index.nil? }
                 .sort_by { |run| [run.started_at || run.created_at, run.created_at] }
    current_stage = Ztranscribe::MediaSource::STAGE_ORDER.reverse.find do |stage|
      runs.any? { |run| run.stage == stage && run.status == "done" }
    end

    {
      "state" => "available",
      "source" => {
        "id" => source.id,
        "source_id" => source.source_id,
        "title" => source.title,
        "ingest_status" => source.ingest_status,
        "current_stage" => current_stage,
        "in_flight" => source.in_flight?,
        "raw_progress" => source.raw_progress,
        "updated_at" => source.updated_at
      },
      "stages" => runs.map do |run|
        {
          "id" => run.id,
          "stage" => run.stage,
          "status" => run.status,
          "started_at" => run.started_at,
          "finished_at" => run.finished_at
        }
      end,
      "panoramic_correlations" => source.panoramic_correlations.order(:created_at).map do |corr|
        {
          "journey_id" => corr.journey_id,
          "run_id" => corr.run_id,
          "correlation_id" => corr.correlation_id,
          "workflow_id" => corr.workflow_id,
          "flow_id" => corr.flow_id
        }
      end
    }
  rescue StandardError
    nil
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
