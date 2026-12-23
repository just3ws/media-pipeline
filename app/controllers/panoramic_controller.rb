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
    @flow_census = PanoramicFlowPillar.census
    @audit_report = PanoramicAuditService.report
    @temporal_timeline = PanoramicWindowComparisonService.timeline(since: 7.days.ago, bucket_hours: 24)
  end

  def audit
    since = params[:since].present? ? Time.iso8601(params[:since].to_s) : 7.days.ago
    render json: PanoramicAuditService.report(since: since)
  rescue ArgumentError
    render json: { error: "Invalid since timestamp; expected ISO8601." }, status: :unprocessable_entity
  end

  def compare
    @runs = PanoramicRunQueryService.recent(limit: 100)
    @recent_commits = PanoramicWindowComparisonService.recent_commits(limit: 25)

    if params[:baseline_run_id].present? && params[:candidate_run_id].present?
      begin
        @comparison = PanoramicComparisonService.compare(
          baseline_run_id: params[:baseline_run_id],
          candidate_run_id: params[:candidate_run_id]
        )
      rescue PanoramicComparisonService::IncompatibleRuns => error
        @comparison_error = error.message
      rescue ActiveRecord::RecordNotFound, ArgumentError
        @comparison_error = "Select two valid Panoramic runs to compare."
      end
    end

    resolve_window_comparison!
  end

  def compare_windows
    resolve_window_comparison!
    if @window_comparison_error.present?
      render json: { error: @window_comparison_error }, status: :unprocessable_entity
    elsif @window_comparison.present?
      render json: @window_comparison
    else
      render json: PanoramicWindowComparisonService.preset(key: "72h")
    end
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
    origin = request.headers["Origin"].to_s
    if origin.match?(%r{\Ahttps?://(localhost|127\.0\.0\.1)(:\d+)?\z})
      response.set_header("Access-Control-Allow-Origin", origin)
      response.set_header("Vary", "Origin")
    end
    render json: PanoramicOrbitTopologyService.build(window: params[:window].presence || "all")
  end

  def catalog
    render json: PanoramicCatalogService.load.as_json
  rescue PanoramicCatalogService::InvalidCatalog => error
    Rails.logger.error("Panoramic catalog validation failed: #{error.message}")
    head :unprocessable_entity
  rescue PanoramicOutcomeContractService::InvalidContract => error
    Rails.logger.error("Panoramic outcome contract validation failed: #{error.message}")
    head :unprocessable_entity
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

    run_data = PanoramicRunQueryService.fetch(@run_id)
    @panoramic_run = run_data.fetch(:run)
    @start_event = run_data[:start_event]
    @run_metadata = run_data.fetch(:metadata)
    @asset = run_data[:asset]
    @events = run_data.fetch(:events)
    @points = run_data.fetch(:points)
    if request.format.json?
      render json: {
        run: @panoramic_run.slice(:id, :journey_id, :correlation_id, :workflow_id, :flow_id,
          :contract_version, :run_class, :intent_id, :actor_kind, :trigger, :status, :parent_run_id,
          :parent_checkpoint_id, :ingress_id, :terminal_observation_id, :causation_id,
          :ingress_boundary_uri, :terminal_boundary_uri, :surface_flow_id,
          :started_at, :completed_at, :path_duration_ms),
        media_asset_id: @asset&.id,
        metadata: @run_metadata,
        observations: @points
      }
      return
    end

    @flow_definition = PanoramicFlowRegistry.fetch(@panoramic_run.flow_id)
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
    @canonical_status = @asset ? CanonicalTranscriptionStatusService.fetch(@asset.video_id) : {}
    @child_runs = PanoramicRun.includes(:panoramic_observations).where(parent_run_id: @run_id).order(:started_at).to_a
    @surface_boundaries = PanoramicBoundaryEvent.for_runs([@run_id] + @child_runs.map(&:id)).to_a
    @error_occurrences = PipelineErrorOccurrence.where(panoramic_run_id: [@run_id] + @child_runs.map(&:id)).order(:occurred_at).to_a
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
    @run_metadata["flow_id"].presence || PanoramicFlowRegistry::DEFAULT_FLOW_ID
  end

  def resolve_window_comparison!
    flow_id = params[:flow_id].presence || PanoramicFlowRegistry::DEFAULT_FLOW_ID
    if params[:commit_sha].present?
      hours = (params[:hours].presence || 48).to_i
      @window_comparison = PanoramicWindowComparisonService.before_and_after_commit(
        sha: params[:commit_sha], hours: hours, flow_id: flow_id
      )
    elsif params[:preset].present?
      @window_comparison = PanoramicWindowComparisonService.preset(key: params[:preset], flow_id: flow_id)
    elsif params[:baseline_from].present? && params[:baseline_to].present? &&
        params[:candidate_from].present? && params[:candidate_to].present?
      @window_comparison = PanoramicWindowComparisonService.compare(
        baseline_from: params[:baseline_from], baseline_to: params[:baseline_to],
        candidate_from: params[:candidate_from], candidate_to: params[:candidate_to],
        flow_id: flow_id
      )
    end
  rescue PanoramicWindowComparisonService::InvalidCommit, ArgumentError => error
    @window_comparison_error = error.message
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
    return @panoramic_run.status.humanize unless @asset && @start_event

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
    return "Published, canonical distillation isolated" if @asset.processed? && @canonical_point && @canonical_point["outcome"] == "degraded"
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
end
