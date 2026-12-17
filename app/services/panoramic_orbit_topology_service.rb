# frozen_string_literal: true

class PanoramicOrbitTopologyService
  WINDOWS = { "24h" => 24.hours, "7d" => 7.days, "30d" => 30.days, "all" => nil }.freeze

  def self.build(window: "all")
    new(window: window).build
  end

  def initialize(window: "all")
    @window = WINDOWS.key?(window.to_s) ? window.to_s : "all"
    @since = WINDOWS[@window] ? Time.current - WINDOWS[@window] : nil
  end

  def build
    mp_def = PanoramicFlowRegistry.fetch("media-publication.v3")
    zt_def = PanoramicFlowRegistry.fetch("ztranscribe.v1")
    mp_cal = PanoramicCalibrationService.report(
      workflow_id: mp_def.workflow_id,
      flow_id: mp_def.flow_id,
      run_class: "operational",
      since: @since
    )
    zt_cal = PanoramicCalibrationService.report(
      workflow_id: zt_def.workflow_id,
      flow_id: zt_def.flow_id,
      run_class: "operational",
      since: @since
    )
    health = ZtranscribeSubsystemHealthService.check
    zt_stats = load_ztranscribe_engine_stats
    census = PanoramicFlowPillar.census

    nodes, edges, cp_to_uid = build_constellation(mp_def, zt_def, mp_cal, zt_cal, health)
    journeys = build_journeys(cp_to_uid, nodes)

    {
      summary: {
        window: @window,
        mp_runs: mp_cal[:run_count],
        mp_outcomes: mp_cal[:run_outcomes],
        mp_p50_ms: mp_cal.dig(:path_duration, :percentiles, :p50),
        mp_p95_ms: mp_cal.dig(:path_duration, :percentiles, :p95),
        ztranscribe_runs: zt_stats[:pipeline_runs],
        ztranscribe_panoramic_runs: zt_cal[:run_count],
        ztranscribe_error: zt_stats[:error],
        ztranscribe_status: health[:status].to_s,
        journey_count: journeys.size,
        discrete_flow_count: census[:discrete_flow_count],
        intersection_hub_count: census[:intersection_hub_count],
        pillar_coverage_complete: census.dig(:coverage, :complete),
        observed_boundaries: census[:observed_boundary_stats],
        evidence_state: census.dig(:evidence_matrix, :state)
      },
      flow_pillar: {
        discrete_flow_count: census[:discrete_flow_count],
        domains: census[:domains],
        coverage: census[:coverage],
        evidence_matrix: census[:evidence_matrix],
        intersection_hubs: census[:intersection_hubs]
      },
      stage_headers: build_stage_headers(mp_def),
      z_planes: [
        { z: -250, label: "Z- · ERROR & HOLD OFFRAMPS", color: "#ef4444" },
        { z: -75, label: "Z0 · media-publication.v3 (PRIMARY)", color: "#38bdf8" },
        { z: 235, label: "Z+ · ztranscribe.v1 (TRACEPARENT BRIDGE)", color: "#a855f7" }
      ],
      nodes: nodes,
      edges: edges,
      journeys: journeys
    }
  end

  private

  def build_constellation(mp_def, zt_def, mp_cal, zt_cal, health)
    cp_map = Array(mp_cal[:checkpoints]).index_by { |c| c[:checkpoint_id] }
    zt_cp_map = Array(zt_cal[:checkpoints]).index_by { |c| c[:checkpoint_id] }
    nodes, edges = [], []
    cp_to_uid = {}

    append_flow(mp_def, z_base: -75, cp_map: cp_map, health: health, nodes: nodes, edges: edges, cp_to_uid: cp_to_uid)
    append_flow(zt_def, z_base: 235, cp_map: zt_cp_map, health: health, nodes: nodes, edges: edges, cp_to_uid: cp_to_uid)
    append_bridges(nodes, edges)
    [nodes, edges, cp_to_uid]
  end

  def append_bridges(nodes, edges)
    uids = nodes.map { |n| n[:uid] }
    if uids.include?("media-publication.v3:local_transcription") && uids.include?("ztranscribe.v1:start_fast_wav")
      edges << { from: "media-publication.v3:local_transcription", to: "ztranscribe.v1:start_fast_wav", bridge: true, flow_id: "bridge" }
    end
    if uids.include?("media-publication.v3:canonical_transcription") && uids.include?("ztranscribe.v1:start_canonical_url")
      edges << { from: "media-publication.v3:canonical_transcription", to: "ztranscribe.v1:start_canonical_url", bridge: true, flow_id: "bridge" }
    end
  end

  def append_flow(defn, z_base:, cp_map:, health:, nodes:, edges:, cp_to_uid:)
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
      Array(node["checkpoint_ids"]).each { |cid| cp_to_uid[cid] = uid }

      cp_stat = Array(node["checkpoint_ids"]).filter_map { |cid| cp_map[cid] }.first
      nodes << build_node_payload(defn, node, uid, sid, s_idx, stage_ids.size, row_idx, z_base, is_error, health, cp_stat)

      if prev_main
        edges << { from: prev_main, to: uid, flow_id: defn.flow_id, is_error: is_error }
      end
      prev_main = uid unless is_error
    end
  end

  def build_node_payload(defn, node, uid, sid, s_idx, stage_count, row_idx, z_base, is_error, health, cp_stat)
    dur = cp_stat ? cp_stat[:duration] : {}
    pct = dur[:percentiles] || {}
    routes = format_routes(cp_stat ? cp_stat[:routes] : {})
    pass_pct = aggregate_pass_pct(routes)

    {
      uid: uid, id: node["id"], flow_id: defn.flow_id, kind: node["kind"], stage: sid,
      layer: orbit_layer_for_stage(sid),
      name: node["name"].to_s, short_label: node["name"].to_s.truncate(26),
      description: node["description"].to_s, service_task: node["service_task"],
      sli: node["sli"], runbook: node["runbook"], is_error: is_error,
      health: orbit_node_health(defn.flow_id, node["id"].to_s, is_error, health, cp_stat),
      samples: cp_stat ? cp_stat[:observation_count] : 0,
      error_count: cp_stat ? (cp_stat[:outcomes]["error"].to_i + cp_stat[:outcomes]["failed"].to_i) : 0,
      p50_ms: pct[:p50], p90_ms: pct[:p90], p95_ms: pct[:p95], p99_ms: pct[:p99], mean_ms: dur[:mean],
      outcomes: cp_stat ? cp_stat[:outcomes] : {},
      routes: routes, pass_through_pct: pass_pct,
      offramp_reasons: format_reasons(cp_stat ? cp_stat[:offramp_reasons] : {}),
      x: -520 + (s_idx * (1040.0 / [stage_count - 1, 1].max)) + ((row_idx % 2) * 44),
      y: orbit_y_for_stage(defn.flow_id, sid, row_idx),
      z: z_base + (is_error ? -175 : (row_idx * 42))
    }
  end

  def format_routes(routes_hash)
    routes_hash.map do |rid, stats|
      elig = stats[:eligible].to_i
      cont = stats[:continued].to_i
      off = stats[:offramped].to_i
      pct = elig.positive? ? ((cont.to_f / elig) * 100).round(1) : nil
      { route_id: rid, eligible: elig, continued: cont, offramped: off, pass_through_pct: pct }
    end
  end

  def aggregate_pass_pct(routes)
    elig = routes.sum { |r| r[:eligible] }
    cont = routes.sum { |r| r[:continued] }
    elig.positive? ? ((cont.to_f / elig) * 100).round(1) : nil
  end

  def format_reasons(reasons_hash)
    reasons_hash.map { |(rid, code), count| { route_id: rid, reason_code: code, count: count } }
  end

  def build_journeys(cp_to_uid, nodes)
    canonical = canonical_journeys(nodes)
    runs = PanoramicRun.includes(:media_asset)
      .where(flow_id: "media-publication.v3", run_class: "operational")
    runs = runs.where("started_at >= ?", @since) if @since
    runs = runs.order(started_at: :desc).limit(20).to_a
    return canonical if runs.empty?

    run_ids = runs.map(&:id)
    child_runs = PanoramicRun.where(parent_run_id: run_ids).order(:started_at).to_a
    all_run_ids = run_ids + child_runs.map(&:id)
    children_by_parent = child_runs.group_by(&:parent_run_id)

    boundary_pair_ids = PanoramicBoundaryEvent.where(panoramic_run_id: all_run_ids).distinct.pluck(:boundary_pair_id)
    boundary_events_by_pair = PanoramicBoundaryEvent.where(boundary_pair_id: boundary_pair_ids)
      .order(:observed_at, :id).group_by(&:boundary_pair_id)

    obs_by_run = PanoramicObservation.where(panoramic_run_id: all_run_ids)
      .order(:observed_at, :id)
      .pluck(
        :panoramic_run_id, :checkpoint_id, :outcome, :duration_ms, :gate_id, :decision, :reason_code,
        :observation_uuid, :boundary_role, :paired_ingress_id, :causation_id, :boundary_uri, :trace_id, :span_id,
        :surface_flow_id, :surface
      )
      .group_by(&:first)

    live_journeys = runs.filter_map do |run|
      combined_obs = Array(obs_by_run[run.id])
      Array(children_by_parent[run.id]).each { |cr| combined_obs.concat(Array(obs_by_run[cr.id])) }
      combined_obs.sort_by! { |row| row[1].to_s } if combined_obs.empty?
      steps = build_run_steps(combined_obs, cp_to_uid)
      boundary_events = PanoramicBoundaryEvent.where(panoramic_run_id: [run.id] + Array(children_by_parent[run.id]).map(&:id))
      boundary_pairs = boundary_events.distinct.pluck(:boundary_pair_id)
      surface_boundaries = boundary_pairs.flat_map { |pair_id| Array(boundary_events_by_pair[pair_id]) }
      evidence_state = if steps.empty?
        "unavailable"
      elsif run.status == "completed"
        "success_observed"
      else
        run.status
      end

      asset_label = run.media_asset ? "##{run.media_asset.id} #{run.media_asset.title.presence || run.media_asset.filename}" : "Run #{run.id.to_s[0, 8]}"
      {
        id: run.id.to_s,
        kind: "live_run",
        label: "#{asset_label.truncate(44)} [#{run.status}]",
        flow_id: run.flow_id,
        status: run.status,
        evidence_state: evidence_state,
        evidence_complete: steps.any?,
        surface_boundaries: surface_boundaries.map do |event|
          event.slice(:event_uuid, :boundary_pair_id, :boundary_role, :surface_flow_id, :surface,
            :boundary_uri, :trigger, :outcome, :error_type, :causation_id, :observed_at)
        end,
        asset_id: run.media_asset_id,
        ingress_id: run.ingress_id,
        terminal_observation_id: run.terminal_observation_id,
        causation_id: run.causation_id,
        ingress_boundary_uri: run.ingress_boundary_uri,
        terminal_boundary_uri: run.terminal_boundary_uri,
        child_run_ids: Array(children_by_parent[run.id]).map(&:id),
        path_duration_ms: run.path_duration_ms&.to_f&.round(2),
        started_at: run.started_at&.iso8601,
        steps: steps
      }
    end
    canonical + live_journeys
  end

  def build_run_steps(obs_rows, cp_to_uid)
    steps = []
    obs_rows.each do |_rid, cid, outcome, dur, gate_id, decision, reason, obs_uuid, role, paired_id, cause_id, b_uri, trace_id, span_id, surface_flow_id, surface|
      uid = cp_to_uid[cid]
      next unless uid
      next if steps.last && steps.last[:uid] == uid && outcome == "entry"

      steps << {
        uid: uid, checkpoint_id: cid, outcome: outcome,
        duration_ms: dur&.to_f&.round(2), gate_id: gate_id, decision: decision, reason_code: reason,
        observation_uuid: obs_uuid, boundary_role: role, paired_ingress_id: paired_id,
        causation_id: cause_id, boundary_uri: b_uri, trace_id: trace_id, span_id: span_id,
        surface_flow_id: surface_flow_id, surface: surface
      }
    end
    steps
  end

  def canonical_journeys(nodes)
    mp_happy = nodes.select { |n| n[:flow_id] == "media-publication.v3" && !n[:is_error] }
    zt_happy = nodes.select { |n| n[:flow_id] == "ztranscribe.v1" && !n[:is_error] }
    [
      {
        id: "canonical:mp_happy",
        kind: "canonical",
        label: "Golden Path: Media Intake -> YouTube (v3)",
        flow_id: "media-publication.v3",
        status: "canonical",
        path_duration_ms: nil,
        steps: mp_happy.map { |n| { uid: n[:uid], checkpoint_id: n[:id], outcome: "canonical", duration_ms: n[:p50_ms] } }
      },
      {
        id: "canonical:ztranscribe_full",
        kind: "canonical",
        label: "Golden Path: ztranscribe Metal GPU + Distillation (v1)",
        flow_id: "ztranscribe.v1",
        status: "canonical",
        path_duration_ms: nil,
        steps: zt_happy.map { |n| { uid: n[:uid], checkpoint_id: n[:id], outcome: "canonical", duration_ms: n[:p50_ms] } }
      }
    ]
  end

  def build_stage_headers(mp_def)
    stages = mp_def.stages.is_a?(Hash) ? mp_def.stages.to_a : mp_def.stages.map { |s| s.is_a?(Hash) ? [s["id"], s["label"]] : [s[0], s[1]] }
    count = [stages.size - 1, 1].max
    stages.each_with_index.map do |(sid, label), idx|
      { id: sid, label: label.to_s.upcase, x: -520 + (idx * (1040.0 / count)) }
    end
  end

  def orbit_layer_for_stage(stage_id)
    case stage_id
    when /ingress|intake/ then "L1"
    when /hydrat|enrich|lexical/ then "L2"
    when /infer|transcrib|distill/ then "L3"
    else "L4"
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

  def orbit_node_health(flow_id, node_id, is_error, health, cp_stat)
    return "degraded" if flow_id == "ztranscribe.v1" && node_id.match?(/primed|canonical|distill|vector/) && health.dig(:layers, :context_engine, :status) != :ok

    samples = cp_stat ? cp_stat[:observation_count].to_i : 0
    return "no_data" if samples.zero?

    outcomes = cp_stat ? cp_stat[:outcomes].to_h : {}
    return "error" if is_error || outcomes["error"].to_i.positive? || outcomes["failed"].to_i.positive?
    return "degraded" if outcomes["held"].to_i.positive?

    "ok"
  end

  def load_ztranscribe_engine_stats
    {
      media_sources: Ztranscribe::MediaSource.count,
      pipeline_runs: Ztranscribe::PipelineRun.count,
      jobs: Ztranscribe::Job.count,
      known_terms: Ztranscribe::KnownTerm.count,
      lessons: Ztranscribe::Lesson.count,
      error: nil
    }
  rescue StandardError => e
    { pipeline_runs: nil, error: "#{e.class}: #{e.message}" }
  end
end
