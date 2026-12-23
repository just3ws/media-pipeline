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
    unless response.code.to_i == 200
      return calibration_from_engine(workflow_id: workflow_id, flow_id: flow_id, run_class: run_class, since: since) ||
        { "state" => "unavailable" }
    end

    JSON.parse(response.body).merge("state" => "available")
  rescue StandardError
    calibration_from_engine(workflow_id: workflow_id, flow_id: flow_id, run_class: run_class, since: since) ||
      { "state" => "unavailable" }
  end

  def self.calibration_from_engine(workflow_id:, flow_id:, run_class: "operational", since: nil)
    return nil unless defined?(Ztranscribe::PanoramicCorrelation) && defined?(Ztranscribe::PipelineRun)
    return nil unless Ztranscribe::Record.connection.data_source_exists?("panoramic_correlations")

    scope = Ztranscribe::PanoramicCorrelation.where(workflow_id: workflow_id)
    scope = scope.where(flow_id: flow_id) if flow_id.present?
    scope = scope.where("created_at >= ?", since) if since.present?
    correlations = scope.to_a
    return nil if correlations.empty?

    if defined?(PanoramicRun) && PanoramicRun.table_exists?
      excluded_run_ids = PanoramicRun.where(id: correlations.map(&:run_id)).where.not(run_class: run_class).pluck(:id).to_set
      correlations = correlations.reject { |corr| excluded_run_ids.include?(corr.run_id) }
    end

    media_source_ids = correlations.map(&:media_source_id).uniq
    stage_runs = if media_source_ids.any?
      Ztranscribe::PipelineRun.where(media_source_id: media_source_ids, chunk_index: nil).order(:started_at, :created_at).to_a
    else
      []
    end

    stage_order = defined?(Ztranscribe::MediaSource::STAGE_ORDER) ? Ztranscribe::MediaSource::STAGE_ORDER : []
    grouped = stage_runs.group_by(&:stage)
    ordered_stages = grouped.keys.sort_by { |stage| stage_order.index(stage) || stage_order.length }

    checkpoints = ordered_stages.map do |stage|
      runs = grouped.fetch(stage)
      outcomes = runs.each_with_object(Hash.new(0)) { |run, acc| acc[run.status.to_s] += 1 }
      durations = runs.filter_map do |run|
        next unless run.started_at && run.finished_at

        ((run.finished_at - run.started_at) * 1000.0).round(2)
      end
      {
        "checkpoint_id" => "canonical_transcription.#{stage}",
        "observation_count" => runs.size,
        "outcomes" => outcomes,
        "duration_ms" => PanoramicView::Calibration.distribution(durations).deep_stringify_keys
      }
    end

    {
      "state" => "database_direct",
      "run_count" => correlations.map(&:run_id).uniq.size,
      "journey_count" => correlations.map(&:journey_id).uniq.size,
      "checkpoints" => checkpoints
    }
  rescue StandardError
    nil
  end
end
