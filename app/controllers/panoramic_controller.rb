# frozen_string_literal: true

class PanoramicController < ApplicationController
  RUN_ID_FORMAT = /\A[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\z/i

  def index
    @runs = MediaAssetEvent
      .where(event_type: "panoramic_trail_started")
      .includes(media_asset: :media_target)
      .order(created_at: :desc, id: :desc)
      .limit(100)
  end

  def flow_bpmn
    send_data PanoramicBpmnExporter.new.to_xml,
      type: "application/xml; charset=utf-8",
      disposition: "attachment",
      filename: "#{PanoramicTrailService::FLOW_ID}.bpmn"
  end

  def show
    @run_id = params[:run_id].to_s
    return head :not_found unless @run_id.match?(RUN_ID_FORMAT)

    @start_event = MediaAssetEvent
      .where(event_type: "panoramic_trail_started")
      .where("details -> 'pv' ->> 'run_id' = ?", @run_id)
      .first
    return head :not_found unless @start_event

    @asset = @start_event.media_asset
    @events = @asset.media_asset_events
      .where("details -> 'pv' ->> 'run_id' = ?", @run_id)
      .order(:created_at, :id)
      .to_a
    @points = @events.filter_map do |event|
      pv = event.details.to_h["pv"]
      pv.present? ? pv.merge("event_id" => event.id, "created_at" => event.created_at, "duration_ms" => event.duration_ms) : nil
    end
    derive_checkpoint_durations!(@points)
    @conformance = checkpoint_conformance(@points)
    @lanes = PanoramicTrailService::STAGES.map do |stage, label|
      [stage, label, @points.select { |point| point["stage"] == stage }]
    end
    @canonical_point = @points.reverse.find { |point| point["stage"] == "canonical_transcription" }
    @canonical_status = CanonicalTranscriptionStatusService.fetch(@asset.video_id)
    @status = run_status
  end

  private

  def checkpoint_conformance(points)
    evidence = points.group_by { |point| point["point_id"] }
    not_reached = []
    outcomes = ->(point_id) { Array(evidence[point_id]).map { |point| point["outcome"] } }

    if (outcomes.call("enrichment.process") & %w[error deferred]).any?
      not_reached.concat(%w[enrichment.title_review_gate publication.quota_gate publication.execute publication.complete transcription.canonical_enqueue])
    elsif outcomes.call("enrichment.title_review_gate").include?("review_required")
      not_reached.concat(%w[publication.quota_gate publication.execute publication.complete transcription.canonical_enqueue])
    elsif outcomes.call("publication.quota_gate").include?("deferred")
      not_reached.concat(%w[publication.execute publication.complete transcription.canonical_enqueue])
    elsif (outcomes.call("publication.execute") & %w[error deferred]).any?
      not_reached.concat(%w[publication.complete transcription.canonical_enqueue])
    end

    PanoramicTrailService::FLOW_DEFINITION.expected_checkpoints.map do |point_id|
      status = "observed" if evidence.key?(point_id)
      status ||= "not_reached" if not_reached.include?(point_id)
      status ||= "missing"
      { "point_id" => point_id, "status" => status }
    end
  end

  def run_status
    return "Attention required" if @canonical_point && @canonical_point["outcome"] == "error"
    return "Failed" if @asset.failed?
    return "Held for review" if @asset.blocked?
    return "Dry run" if @asset.processed? && @canonical_point && @canonical_point["outcome"] == "skipped"
    return "Published, transcription submitted" if @asset.processed? && @canonical_point && @canonical_point["outcome"] == "exit"
    return "Incomplete evidence" if @asset.processed?

    "In progress"
  end

  def derive_checkpoint_durations!(points)
    open_points = Hash.new { |hash, key| hash[key] = [] }
    points.each do |point|
      key = [point["stage"], point["point_id"]]
      if point["outcome"] == "entry"
        open_points[key] << point
      elsif point["duration_ms"].blank? && (entry = open_points[key].pop)
        point["duration_ms"] = ((point["created_at"] - entry["created_at"]) * 1000).round(2)
      end
    end
  end
end
