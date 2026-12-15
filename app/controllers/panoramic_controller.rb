# frozen_string_literal: true

class PanoramicController < ApplicationController
  RUN_ID_FORMAT = /\A[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\z/i

  def index
    @runs = PanoramicRunQueryService.recent(limit: 100)
    definition = PanoramicFlowRegistry.default
    @calibration = PanoramicCalibrationService.report(
      workflow_id: definition.workflow_id,
      flow_id: definition.flow_id,
      run_class: "operational",
      include_downstream: true
    )
    @slo_evaluations = PanoramicSloEvaluation.order(window_ended_at: :desc).limit(20)
  end

  def compare
    @runs = PanoramicRunQueryService.recent(limit: 100)
    return unless params[:baseline_run_id].present? && params[:candidate_run_id].present?

    @comparison = PanoramicComparisonService.compare(
      baseline_run_id: params[:baseline_run_id],
      candidate_run_id: params[:candidate_run_id]
    )
  rescue PanoramicComparisonService::IncompatibleRuns => error
    @comparison_error = error.message
  rescue ActiveRecord::RecordNotFound, ArgumentError
    @comparison_error = "Select two valid Panoramic runs to compare."
  end

  ALLOWED_FLOW_IDS = %w[media-publication.v1 media-publication.v2 media-publication.v3 ztranscribe.v1].freeze

  def diagram
    requested_id = params[:flow_id].presence || params[:flow].presence || PanoramicFlowRegistry::DEFAULT_FLOW_ID
    @flow_id = ALLOWED_FLOW_IDS.include?(requested_id) ? requested_id : PanoramicFlowRegistry::DEFAULT_FLOW_ID
    @definition = PanoramicFlowRegistry.fetch(@flow_id)
    @subsystem_health = ZtranscribeSubsystemHealthService.check
    @calibration = PanoramicCalibrationService.report(
      workflow_id: @definition.workflow_id,
      flow_id: @definition.flow_id,
      run_class: "operational",
      include_downstream: true
    )
  end

  def ztranscribe
    @flow_id = "ztranscribe.v1"
    @definition = PanoramicFlowRegistry.fetch(@flow_id)
    @subsystem_health = ZtranscribeSubsystemHealthService.check
    @calibration = PanoramicCalibrationService.report(
      workflow_id: @definition.workflow_id,
      flow_id: @definition.flow_id,
      run_class: "operational",
      include_downstream: true
    )
    @ztranscribe_engine_stats = load_ztranscribe_engine_stats
    render :diagram
  end

  def atlas
    send_data(
      PanoramicAtlasBuilder.render_html,
      type: "text/html; charset=utf-8",
      disposition: "inline"
    )
  end

  def orbit
    @flow_id = params[:flow_id].presence || PanoramicFlowRegistry::DEFAULT_FLOW_ID
  end

  def graph
    mp_def = PanoramicFlowRegistry.fetch("media-publication.v3")
    zt_def = PanoramicFlowRegistry.fetch("ztranscribe.v1")
    mp_cal = PanoramicCalibrationService.report(workflow_id: mp_def.workflow_id, flow_id: mp_def.flow_id, run_class: "operational")
    health = ZtranscribeSubsystemHealthService.check
    zt_stats = load_ztranscribe_engine_stats || {}

    nodes, edges = build_orbit_topology(mp_def, zt_def, mp_cal, health)
    render json: {
      summary: {
        mp_runs: mp_cal[:run_count],
        ztranscribe_runs: zt_stats[:pipeline_runs] || 0,
        ztranscribe_status: health[:status].to_s
      },
      nodes: nodes,
      edges: edges
    }
  end

  def flow_bpmn
    requested_id = params[:flow_id].presence || params[:flow].presence || PanoramicFlowRegistry::DEFAULT_FLOW_ID
    flow_id = ALLOWED_FLOW_IDS.include?(requested_id) ? requested_id : PanoramicFlowRegistry::DEFAULT_FLOW_ID
    definition = PanoramicFlowRegistry.fetch(flow_id)
    send_data PanoramicBpmnExporter.new(definition: definition).to_xml,
      type: "application/xml; charset=utf-8",
      disposition: "attachment",
      filename: "#{definition.flow_id}.bpmn"
  end

  def diagram_svg
    requested_id = params[:flow_id].presence || params[:flow].presence || PanoramicFlowRegistry::DEFAULT_FLOW_ID
    flow_id = ALLOWED_FLOW_IDS.include?(requested_id) ? requested_id : PanoramicFlowRegistry::DEFAULT_FLOW_ID
    nested = ActiveModel::Type::Boolean.new.cast(params[:nested]) || false
    svg = PanoramicD2Renderer.render_live_svg(flow_id: flow_id, nested: nested)
    send_data svg, type: "image/svg+xml; charset=utf-8", disposition: "inline", filename: "#{flow_id}#{nested ? '.nested' : ''}.svg"
  end

  def ztranscribe_diagram_svg
    svg = PanoramicD2Renderer.render_live_svg(flow_id: "ztranscribe.v1", nested: false)
    send_data svg, type: "image/svg+xml; charset=utf-8", disposition: "inline", filename: "ztranscribe.v1.svg"
  end

  def run_diagram_svg
    run_id = params[:run_id].to_s
    return head :not_found unless run_id.match?(RUN_ID_FORMAT)

    run = PanoramicRun.find_by(id: run_id)
    return head :not_found unless run

    nested = ActiveModel::Type::Boolean.new.cast(params[:nested]) || false
    svg = PanoramicD2Renderer.render_live_svg(flow_id: run.flow_id, run: run, nested: nested)
    send_data svg, type: "image/svg+xml; charset=utf-8", disposition: "inline", filename: "#{run.flow_id}-#{run.id}.svg"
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
    @flow_definition = PanoramicFlowRegistry.fetch(started_flow_id)
    @conformance = checkpoint_conformance(@points, @flow_definition)
    @flow_columns = @flow_definition.expected_checkpoints
    @flow_columns.unshift("intake.detected") if @points.any? { |point| point["point_id"] == "intake.detected" }
    observed_columns = @points.map { |point| point["point_id"] }.compact.uniq
    @unmapped_checkpoint_ids = observed_columns - @flow_columns
    @flow_columns.concat(@unmapped_checkpoint_ids)
    @component_lanes = @points.group_by { |point| point["component"].presence || "unknown" }
      .sort_by { |component, _points| component }
    @points_by_component_and_checkpoint = @component_lanes.to_h do |component, points|
      [component, points.group_by { |point| point["point_id"] }]
    end
    @canonical_point = @points.reverse.find { |point| point["point_id"] == "transcription.canonical_enqueue" }
    @canonical_status = CanonicalTranscriptionStatusService.fetch(@asset.video_id)
    @status = run_status
    @visualizer = PanoramicRunVisualizer.new(
      points: @points,
      asset: @asset,
      flow_definition: @flow_definition,
      canonical_status: @canonical_status,
      run_id: @run_id
    )
  end

  private

  def started_flow_id
    @start_event.details.to_h.dig("pv", "flow_id").presence || PanoramicFlowRegistry::DEFAULT_FLOW_ID
  end

  def checkpoint_conformance(points, definition)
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

    definition.expected_checkpoints.map do |point_id|
      status = "observed" if evidence.key?(point_id)
      status ||= "not_reached" if not_reached.include?(point_id)
      status ||= "missing"
      { "point_id" => point_id, "status" => status }
    end
  end

  def run_status
    return "Canceled by operator" if @asset.canceled?
    return "Duplicate linked to canonical asset" if @asset.duplicate?
    if @points.any? { |point| point["point_id"] == "lifecycle.worker_interrupt" && point["outcome"] == "interrupted" }
      return "Interrupted; recoverable"
    end
    return "Published after operator recovery" if @asset.processed? && @points.any? { |point| point["outcome"] == "error" }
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

  def load_ztranscribe_engine_stats
    {
      media_sources: Ztranscribe::MediaSource.count,
      pipeline_runs: Ztranscribe::PipelineRun.count,
      jobs: Ztranscribe::Job.count,
      known_terms: Ztranscribe::KnownTerm.count,
      lessons: Ztranscribe::Lesson.count
    }
  rescue StandardError
    nil
  end

  def build_orbit_topology(mp_def, zt_def, mp_cal, health)
    cp_map = Array(mp_cal[:checkpoints]).index_by { |c| c[:checkpoint_id] }
    nodes, edges = [], []

    append_flow_to_orbit(mp_def, z_base: -30, cp_map: cp_map, health: health, nodes: nodes, edges: edges)
    append_flow_to_orbit(zt_def, z_base: 190, cp_map: {}, health: health, nodes: nodes, edges: edges)

    if nodes.any? { |n| n[:uid] == "media-publication.v3:transcribe" } && nodes.any? { |n| n[:uid] == "ztranscribe.v1:start_fast_wav" }
      edges << { from: "media-publication.v3:transcribe", to: "ztranscribe.v1:start_fast_wav", bridge: true, flow_id: "bridge" }
    end
    if nodes.any? { |n| n[:uid] == "media-publication.v3:canonical_transcription" } && nodes.any? { |n| n[:uid] == "ztranscribe.v1:start_canonical_url" }
      edges << { from: "media-publication.v3:canonical_transcription", to: "ztranscribe.v1:start_canonical_url", bridge: true, flow_id: "bridge" }
    end
    [nodes, edges]
  end

  def append_flow_to_orbit(defn, z_base:, cp_map:, health:, nodes:, edges:)
    stage_ids = defn.stages.is_a?(Hash) ? defn.stages.keys : defn.stages.map { |s| s.is_a?(Hash) ? s["id"] : s.first }
    stage_buckets = Hash.new(0)
    prev_main = nil

    defn.nodes.each do |node|
      sid = node["stage"].to_s
      s_idx = stage_ids.index(sid) || 0
      row_idx = stage_buckets[sid]
      stage_buckets[sid] += 1
      is_error = node["id"].to_s.match?(/error|fail|hold|duplicate|noop/)
      uid = "#{defn.flow_id}:#{node["id"]}"
      cp_stat = Array(node["checkpoint_ids"]).filter_map { |cid| cp_map[cid] }.first
      node_health = orbit_node_health(defn.flow_id, node["id"].to_s, is_error, health)

      nodes << {
        uid: uid, id: node["id"], flow_id: defn.flow_id, kind: node["kind"], stage: sid,
        name: node["name"].to_s, short_label: node["name"].to_s.truncate(26),
        description: node["description"].to_s, service_task: node["service_task"],
        sli: node["sli"], runbook: node["runbook"], is_error: is_error, health: node_health,
        samples: cp_stat ? cp_stat[:observation_count] : 0,
        p95_ms: cp_stat&.dig(:duration, :percentiles, :p95),
        x: -440 + (s_idx * (880.0 / [stage_ids.size - 1, 1].max)) + ((row_idx % 2) * 34),
        y: orbit_y_for_stage(defn.flow_id, sid, row_idx),
        z: z_base + (is_error ? -145 : (row_idx * 26))
      }

      if prev_main && !is_error
        edges << { from: prev_main, to: uid, flow_id: defn.flow_id, is_error: false }
      elsif prev_main && is_error
        edges << { from: prev_main, to: uid, flow_id: defn.flow_id, is_error: true }
      end
      prev_main = uid unless is_error
    end
  end

  def orbit_y_for_stage(flow_id, stage_id, row_idx)
    base = case stage_id
    when /ingress|intake/ then -115
    when /hydrat|enrich|lexical/ then -10
    when /infer|transcrib|distill/ then 95
    else 185
    end
    base + (flow_id == "ztranscribe.v1" ? 18 : 0) + ((row_idx % 3) * 18)
  end

  def orbit_node_health(flow_id, node_id, is_error, health)
    return "error" if is_error
    return "degraded" if flow_id == "ztranscribe.v1" && node_id.match?(/primed|canonical|distill|vector/) && health.dig(:layers, :context_engine, :status) != :ok

    "ok"
  end
end
