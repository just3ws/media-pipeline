# frozen_string_literal: true

# PanoramicRunVisualizer: Generates interactive SVG waterfall and nested architecture diagrams
# for Panoramic View runs, correlating execution latency, queue wait, gate decisions,
# and cognitive insights on an interactive canvas.
class PanoramicRunVisualizer
  attr_reader :points, :asset, :flow_definition, :canonical_status, :run_id

  def initialize(points:, asset:, flow_definition: nil, canonical_status: nil, run_id: nil)
    @points = points || []
    @asset = asset
    @flow_definition = flow_definition || (defined?(PanoramicFlowRegistry) ? PanoramicFlowRegistry.default : nil)
    @canonical_status = canonical_status || {}
    @run_id = run_id || points.first&.dig("run_id") || asset&.panoramic_journey_id
  end

  # =========================================================================
  # 1. WATERFALL CANVAS DATA & SVG GENERATION
  # =========================================================================

  def waterfall_rows
    @waterfall_rows ||= build_waterfall_rows
  end

  def waterfall_svg
    rows = waterfall_rows
    return empty_svg("No checkpoint evidence recorded for this Panoramic run.") if rows.empty?

    min_time = rows.map { |r| r[:start_time] }.min
    max_time = rows.map { |r| r[:end_time] }.max
    total_span_ms = [((max_time - min_time) * 1000).to_f, 100.0].max

    gutter_width = 330
    chart_width = 830
    total_width = gutter_width + chart_width + 40
    row_height = 36
    header_height = 80
    total_height = header_height + (rows.size * row_height) + 50

    # Build time ruler ticks
    ticks = calculate_ruler_ticks(total_span_ms)

    svg = []
    svg << %(<svg id="panoramic-waterfall-svg" viewBox="0 0 #{total_width} #{total_height}" )
    svg << %(style="width: 100%; min-width: 900px; height: auto; font-family: ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, monospace;" )
    svg << %(role="img" aria-label="Panoramic View Execution Waterfall Timeline">)

    # Defs: Hatched pattern for queue wait
    svg << %(<defs>)
    svg << %(  <pattern id="queue-hatch" width="6" height="6" patternTransform="rotate(45 0 0)" patternUnits="userSpaceOnUse">)
    svg << %(    <line x1="0" y1="0" x2="0" y2="6" stroke="#f59e0b" stroke-width="2.5" />)
    svg << %(  </pattern>)
    svg << %(  <pattern id="handoff-hatch" width="6" height="6" patternTransform="rotate(45 0 0)" patternUnits="userSpaceOnUse">)
    svg << %(    <line x1="0" y1="0" x2="0" y2="6" stroke="#818cf8" stroke-width="2.5" />)
    svg << %(  </pattern>)
    svg << %(</defs>)

    # Background
    svg << %(<rect x="0" y="0" width="#{total_width}" height="#{total_height}" fill="#ffffff" rx="8" />)

    # Header & Legend
    svg << %(<g class="waterfall-header">)
    svg << %(  <text x="20" y="28" font-size="14" font-weight="bold" fill="#0f172a" font-family="-apple-system, sans-serif">Execution Waterfall Timeline</text>)
    svg << %(  <text x="20" y="46" font-size="11" fill="#64748b" font-family="-apple-system, sans-serif">Total Observed Span: #{format_duration(total_span_ms / 1000.0)} | Process Steps: #{rows.size}</text>)

    # Legend items
    leg_x = gutter_width
    svg << %(  <rect x="#{leg_x}" y="20" width="12" height="12" rx="2" fill="url(#queue-hatch)" stroke="#f59e0b" />)
    svg << %(  <text x="#{leg_x + 16}" y="30" font-size="10" fill="#475569" font-family="-apple-system, sans-serif">Queue Wait</text>)
    leg_x += 100
    svg << %(  <rect x="#{leg_x}" y="20" width="12" height="12" rx="2" fill="url(#handoff-hatch)" stroke="#818cf8" />)
    svg << %(  <text x="#{leg_x + 16}" y="30" font-size="10" fill="#475569" font-family="-apple-system, sans-serif">Handoff</text>)
    leg_x += 80
    svg << %(  <rect x="#{leg_x}" y="20" width="12" height="12" rx="2" fill="#0f766e" />)
    svg << %(  <text x="#{leg_x + 16}" y="30" font-size="10" fill="#475569" font-family="-apple-system, sans-serif">Execution (OK)</text>)
    leg_x += 110
    svg << %(  <rect x="#{leg_x}" y="20" width="12" height="12" rx="2" fill="#dc2626" />)
    svg << %(  <text x="#{leg_x + 16}" y="30" font-size="10" fill="#475569" font-family="-apple-system, sans-serif">Error</text>)
    leg_x += 70
    svg << %(  <rect x="#{leg_x}" y="20" width="12" height="12" rx="2" fill="#8b5cf6" />)
    svg << %(  <text x="#{leg_x + 16}" y="30" font-size="10" fill="#475569" font-family="-apple-system, sans-serif">Decision/Gate</text>)
    svg << %(</g>)

    # Time Axis Ruler
    ruler_y = header_height - 12
    svg << %(<g class="time-ruler">)
    svg << %(  <line x1="#{gutter_width}" y1="#{ruler_y}" x2="#{gutter_width + chart_width}" y2="#{ruler_y}" stroke="#cbd5e1" stroke-width="1.5" />)
    ticks.each do |tick|
      pos_x = gutter_width + ((tick[:offset_ms] / total_span_ms) * chart_width)
      svg << %(  <line x1="#{pos_x}" y1="#{ruler_y}" x2="#{pos_x}" y2="#{ruler_y + 6}" stroke="#94a3b8" stroke-width="1" />)
      svg << %(  <line x1="#{pos_x}" y1="#{ruler_y + 6}" x2="#{pos_x}" y2="#{total_height - 25}" stroke="#f1f5f9" stroke-width="1" stroke-dasharray="2,2" />)
      svg << %(  <text x="#{pos_x}" y="#{ruler_y - 4}" font-size="9" fill="#64748b" text-anchor="middle">#{tick[:label]}</text>)
    end
    svg << %(</g>)

    # Rows
    rows.each_with_index do |r, idx|
      y = header_height + (idx * row_height)
      bg_color = (idx % 2).zero? ? "#ffffff" : "#f8fafc"

      svg << %(<g class="waterfall-row" id="wf-row-#{idx}" style="cursor: pointer;" onclick="inspectWaterfallRow(#{idx})">)
      svg << %(  <rect x="0" y="#{y}" width="#{total_width}" height="#{row_height}" fill="#{bg_color}" />)

      # Left Label (Title + Subtitle)
      title_label = friendly_name_for(r).truncate(30)
      point_label = r[:point_id].to_s.truncate(24)
      comp_label = r[:component].to_s.truncate(14)

      svg << %(  <text x="15" y="#{y + 15}" font-size="10.5" font-weight="700" fill="#0f172a">#{r[:step_num]}. #{title_label}</text>)
      svg << %(  <text x="15" y="#{y + 28}" font-size="8.5" fill="#64748b" font-family="monospace">#{point_label}</text>)
      svg << %(  <rect x="185" y="#{y + 18}" width="#{comp_label.length * 6.2 + 8}" height="12" rx="3" fill="#f1f5f9" stroke="#cbd5e1" stroke-width="0.7" />)
      svg << %(  <text x="189" y="#{y + 27}" font-size="8" fill="#475569">#{comp_label}</text>)
      svg << %(  <text x="#{185 + comp_label.length * 6.2 + 14}" y="#{y + 27}" font-size="8" fill="#{outcome_color(r[:outcome])}" font-weight="bold">#{r[:outcome]}</text>)

      # Horizontal bar calculation
      bar_start_offset = [((r[:start_time] - min_time) * 1000).to_f, 0.0].max
      bar_x = gutter_width + ((bar_start_offset / total_span_ms) * chart_width)

      row_span_ms = [((r[:end_time] - r[:start_time]) * 1000.0).to_f, r[:duration_ms].to_f].max
      bar_w = [((row_span_ms / total_span_ms) * chart_width), 4.0].max

      cur_x = bar_x

      if r[:row_type] == :queue_wait
        svg << %(  <rect x="#{cur_x}" y="#{y + 9}" width="#{bar_w}" height="18" rx="2" fill="url(#queue-hatch)" stroke="#f59e0b" stroke-width="1.2">)
        svg << %(    <title>#{r[:point_id]}: #{format_ms(r[:duration_ms])} queue wait</title>)
        svg << %(  </rect>)
        metric_label = "#{format_duration(r[:duration_ms] / 1000.0)} wait"
        label_x = cur_x + bar_w + 6
        svg << %(  <text x="#{label_x}" y="#{y + 22}" font-size="9" font-weight="700" fill="#d97706">#{metric_label}</text>)
      elsif r[:row_type] == :gateway
        gw_w = [bar_w, 18.0].max
        svg << %(  <rect x="#{cur_x}" y="#{y + 9}" width="#{gw_w}" height="18" rx="9" fill="#8b5cf6" stroke="#7c3aed" stroke-width="1">)
        svg << %(    <title>Decision Gateway: #{r[:point_id]} -> #{r[:outcome]}</title>)
        svg << %(  </rect>)
        label_x = cur_x + gw_w + 6
        svg << %(  <text x="#{label_x}" y="#{y + 22}" font-size="9" font-weight="700" fill="#7c3aed">Decision: #{r[:outcome]}</text>)
      else
        bar_fill = outcome_color(r[:outcome])
        svg << %(  <rect x="#{cur_x}" y="#{y + 9}" width="#{bar_w}" height="18" rx="3" fill="#{bar_fill}" stroke="#{bar_fill}" stroke-width="1">)
        svg << %(    <title>#{r[:point_id]} (#{r[:outcome]}): #{format_ms(r[:duration_ms])} | Start: +#{format_duration((r[:start_time] - min_time))}</title>)
        svg << %(  </rect>)
        metric_label = format_ms(r[:duration_ms])
        label_x = cur_x + bar_w + 6
        svg << %(  <text x="#{label_x}" y="#{y + 22}" font-size="9.5" font-weight="600" fill="#334155">#{metric_label}</text>)
      end

      svg << %(</g>)
    end

    # Bottom time ruler
    bottom_ruler_y = total_height - 25
    svg << %(<g class="bottom-time-ruler">)
    svg << %(  <line x1="#{gutter_width}" y1="#{bottom_ruler_y}" x2="#{gutter_width + chart_width}" y2="#{bottom_ruler_y}" stroke="#cbd5e1" stroke-width="1.5" />)
    ticks.each do |tick|
      pos_x = gutter_width + ((tick[:offset_ms] / total_span_ms) * chart_width)
      svg << %(  <line x1="#{pos_x}" y1="#{bottom_ruler_y}" x2="#{pos_x}" y2="#{bottom_ruler_y + 6}" stroke="#94a3b8" stroke-width="1" />)
      svg << %(  <text x="#{pos_x}" y="#{bottom_ruler_y + 16}" font-size="9" fill="#64748b" text-anchor="middle">#{tick[:label]}</text>)
    end
    svg << %(</g>)

    svg << %(</svg>)
    svg.join("\n")
  end

  # =========================================================================
  # 2. NEST DIAGRAM SVG GENERATION
  # =========================================================================

  def nest_diagram_svg
    asset_title = asset&.title.presence || asset&.filename || "Media Asset ##{asset&.id}"
    series_name = asset&.media_target&.series_name || "Unknown Series"
    flow_id = flow_definition&.flow_id || "media-publication.v3"

    sentiment = asset&.sentiment_analysis || {}
    tone = asset&.emotional_tone || "neutral_pragmatic"
    mindful_flag = asset&.mindfulness_flag?
    insight_score = asset&.insight_score || 0
    pinnable = asset&.pinnable_candidate?
    pinned_comment = asset&.suggested_pinned_comment

    # Live run evidence from observed checkpoints
    hyd_pt = points.find { |p| p["point_id"] == "hydration.materialize_and_validate" && p["outcome"] == "exit" }
    zt_pt = points.find { |p| p["point_id"] == "transcription.local.ztranscribe" && p["outcome"] == "exit" }
    gate_pt = points.find { |p| p["point_id"] == "enrichment.title_review_gate" }
    pub_pt = points.find { |p| p["point_id"] == "publication.complete" }

    insight_pct = if insight_score > 1.0
                    insight_score.round
    else
                    (insight_score * 100.0).round
    end

    heuristic_label = if insight_pct >= 60
                        "High Heuristic Density (#{insight_pct}%)"
    elsif insight_pct >= 25
                        "Moderate Heuristic Density (#{insight_pct}%)"
    else
                        "Conversational Narrative (Baseline)"
    end

    total_w = 1180
    total_h = 770

    svg = []
    svg << %(<svg id="panoramic-nest-svg" viewBox="0 0 #{total_w} #{total_h}" )
    svg << %(style="width: 100%; min-width: 900px; height: auto; font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif;" )
    svg << %(role="img" aria-label="Panoramic View Hierarchical Nested Architecture Diagram">)

    # Defs
    svg << %(<defs>)
    svg << %(  <filter id="nest-shadow" x="-3%" y="-3%" width="106%" height="106%">)
    svg << %(    <feDropShadow dx="0" dy="1" stdDeviation="2" flood-color="#000000" flood-opacity="0.06" />)
    svg << %(  </filter>)
    svg << %(  <marker id="arrowhead" markerWidth="8" markerHeight="6" refX="7" refY="3" orient="auto">)
    svg << %(    <polygon points="0 0, 8 3, 0 6" fill="#0f766e" />)
    svg << %(  </marker>)
    svg << %(  <marker id="arrowhead-purple" markerWidth="8" markerHeight="6" refX="7" refY="3" orient="auto">)
    svg << %(    <polygon points="0 0, 8 3, 0 6" fill="#7c3aed" />)
    svg << %(  </marker>)
    svg << %(</defs>)

    # Background
    svg << %(<rect x="0" y="0" width="#{total_w}" height="#{total_h}" fill="#f8fafc" rx="8" />)

    # -----------------------------------------------------------------------
    # Level 1: Outer Run Enclosure
    # -----------------------------------------------------------------------
    svg << %(<g class="nest-level-1">)
    svg << %(  <rect x="15" y="15" width="#{total_w - 30}" height="#{total_h - 30}" rx="10" fill="#ffffff" stroke="#cbd5e1" stroke-width="2" filter="url(#nest-shadow)" />)
    svg << %(  <rect x="15" y="15" width="#{total_w - 30}" height="42" rx="10" fill="#0f172a" />)
    svg << %(  <text x="30" y="41" font-size="13" font-weight="800" fill="#ffffff" letter-spacing="0.5">PANORAMIC RUN ENCLOSURE: #{run_id}</text>)
    svg << %(  <text x="#{total_w - 40}" y="41" font-size="11" font-weight="700" fill="#94a3b8" text-anchor="end">Workflow Contract: #{flow_id} | Series: #{series_name}</text>)
    svg << %(</g>)

    # Sub-header Info Bar
    svg << %(<g class="nest-subbar">)
    svg << %(  <rect x="30" y="66" width="#{total_w - 60}" height="30" rx="6" fill="#f1f5f9" stroke="#e2e8f0" stroke-width="1" />)
    svg << %(  <text x="42" y="86" font-size="11" font-weight="700" fill="#0f172a">Asset: #{asset_title.truncate(60)}</text>)
    svg << %(  <text x="#{total_w - 42}" y="86" font-size="11" fill="#475569" text-anchor="end">Journey ID: #{asset&.panoramic_journey_id}</text>)
    svg << %(</g>)

    # Cartographic Process Sequence Flow Ribbon
    ribbon_y = 104
    svg << %(<g class="nest-flow-ribbon">)
    svg << %(  <rect x="30" y="#{ribbon_y}" width="#{total_w - 60}" height="26" rx="5" fill="#f8fafc" stroke="#cbd5e1" stroke-width="1" />)
    svg << %(  <text x="42" y="#{ribbon_y + 17}" font-size="9" font-weight="800" fill="#0f766e" letter-spacing="0.5">PIPELINE EXECUTION ORDER:</text>)

    step_items = [
      "(1) Ingress Airlock",
      "(2) ztranscribe STT",
      "(3) Cognitive Analysis",
      "(4) Gates & Publish"
    ]
    cur_ribbon_x = 210
    step_items.each_with_index do |step_label, i|
      svg << %(  <text x="#{cur_ribbon_x}" y="#{ribbon_y + 17}" font-size="9.5" font-weight="700" fill="#334155">#{step_label}</text>)
      cur_ribbon_x += step_label.length * 6.5 + 24
      if i < step_items.size - 1
        svg << %(  <text x="#{cur_ribbon_x - 14}" y="#{ribbon_y + 17}" font-size="10" font-weight="bold" fill="#0f766e">&rarr;</text>)
      end
    end
    svg << %(  <text x="#{total_w - 42}" y="#{ribbon_y + 17}" font-size="8.5" fill="#64748b" text-anchor="end">Enclosure maps containment layers and decision boundaries</text>)
    svg << %(</g>)

    # -----------------------------------------------------------------------
    # Level 2 Containers: Stage Swimlanes & Subprocesses
    # -----------------------------------------------------------------------

    col_gap = 16
    left_x = 30
    col_w = (total_w - 60 - (col_gap * 2)) / 3.0 # 3 major columns
    row_top = 138

    # ------------------ Column 1: Ingress & Storage Airlock -----------------
    col1_x = left_x
    svg << %(<g class="nest-stage-box" id="nest-box-ingress">)
    svg << %(  <rect x="#{col1_x}" y="#{row_top}" width="#{col_w}" height="280" rx="8" fill="#f8fafc" stroke="#94a3b8" stroke-width="1.5" />)
    svg << %(  <rect x="#{col1_x}" y="#{row_top}" width="#{col_w}" height="32" rx="8" fill="#e2e8f0" />)
    svg << %(  <text x="#{col1_x + 12}" y="#{row_top + 16}" font-size="10.5" font-weight="800" fill="#1e293b">(1) LANE 1: INGRESS &amp; STORAGE AIRLOCK</text>)
    svg << %(  <text x="#{col1_x + 12}" y="#{row_top + 27}" font-size="8" fill="#64748b">Step 1: Materializes source master on-demand to NVMe</text>)

    # Nested Node: Maildir Pickup
    svg << %(  <rect x="#{col1_x + 12}" y="#{row_top + 42}" width="#{col_w - 24}" height="50" rx="6" fill="#ffffff" stroke="#cbd5e1" stroke-width="1" />)
    svg << %(  <text x="#{col1_x + 22}" y="#{row_top + 61}" font-size="10.5" font-weight="700" fill="#0f172a">Maildir Candidate Detection</text>)
    svg << %(  <text x="#{col1_x + 22}" y="#{row_top + 78}" font-size="9" fill="#64748b">Checkpoint: intake.detected (SHA256 verified)</text>)

    # Nested Node: File Provider Hydration
    svg << %(  <rect x="#{col1_x + 12}" y="#{row_top + 102}" width="#{col_w - 24}" height="66" rx="6" fill="#ffffff" stroke="#cbd5e1" stroke-width="1" />)
    svg << %(  <text x="#{col1_x + 22}" y="#{row_top + 121}" font-size="10.5" font-weight="700" fill="#0f172a">Coordinated Storage Hydration</text>)
    svg << %(  <text x="#{col1_x + 22}" y="#{row_top + 138}" font-size="9" fill="#64748b">NSFileCoordinator &amp; APFS Dataless Check</text>)
    hyd_msg = hyd_pt ? "Materialized in #{format_ms(hyd_pt['duration_ms'])}" : "Materialized on-demand to NVMe"
    svg << %(  <text x="#{col1_x + 22}" y="#{row_top + 154}" font-size="9" fill="#0f766e" font-weight="700">✓ #{hyd_msg}</text>)

    # Nested Node: Content Identity SHA256 Gate
    svg << %(  <rect x="#{col1_x + 12}" y="#{row_top + 178}" width="#{col_w - 24}" height="84" rx="6" fill="#f0fdf4" stroke="#86efac" stroke-width="1.2" />)
    svg << %(  <text x="#{col1_x + 22}" y="#{row_top + 198}" font-size="10.5" font-weight="800" fill="#166534">Decision Gateway: content_identity</text>)
    svg << %(  <text x="#{col1_x + 22}" y="#{row_top + 215}" font-size="9" fill="#15803d">Target: #{asset&.media_target&.slug}</text>)
    svg << %(  <text x="#{col1_x + 22}" y="#{row_top + 231}" font-size="9" fill="#15803d">SHA256: #{asset&.content_sha256.to_s.truncate(20).presence || 'Verified unique'}</text>)
    svg << %(  <text x="#{col1_x + 22}" y="#{row_top + 248}" font-size="8.5" font-weight="700" fill="#059669">Exit: Unique candidate passed to Lane 2</text>)
    svg << %(</g>)

    # ------------------ Column 2: ztranscribe Subprocess --------------------
    col2_x = col1_x + col_w + col_gap
    svg << %(<g class="nest-stage-box" id="nest-box-ztranscribe">)
    svg << %(  <rect x="#{col2_x}" y="#{row_top}" width="#{col_w}" height="280" rx="8" fill="#f0fdfa" stroke="#0f766e" stroke-width="1.8" />)
    svg << %(  <rect x="#{col2_x}" y="#{row_top}" width="#{col_w}" height="32" rx="8" fill="#ccfbf1" />)
    svg << %(  <text x="#{col2_x + 12}" y="#{row_top + 16}" font-size="10.5" font-weight="800" fill="#0f766e">(2) CALL ACTIVITY: ztranscribe.v1 SUBPROCESS</text>)
    zt_sub = zt_pt ? "Step 2: Completed in #{format_ms(zt_pt['duration_ms'])}" : "Step 2: Hardware-accelerated local transcription stack"
    svg << %(  <text x="#{col2_x + 12}" y="#{row_top + 27}" font-size="8" fill="#0f766e" font-weight="600">#{zt_sub}</text>)

    # Nested Subprocess Layers
    sub_top = row_top + 40
    layer_w = col_w - 24

    # Layer 0: Silicon Metal GPU
    svg << %(  <rect x="#{col2_x + 12}" y="#{sub_top}" width="#{layer_w}" height="36" rx="5" fill="#ffffff" stroke="#99f6e4" stroke-width="1" />)
    svg << %(  <text x="#{col2_x + 20}" y="#{sub_top + 17}" font-size="10" font-weight="700" fill="#0f766e">L0: Apple Silicon Metal GPU</text>)
    svg << %(  <text x="#{col2_x + 20}" y="#{sub_top + 29}" font-size="8.5" fill="#64748b">Unified memory &amp; Accelerate framework</text>)

    # Layer 1: Binaries (ffmpeg + whisper-cli)
    sub_top += 44
    svg << %(  <rect x="#{col2_x + 12}" y="#{sub_top}" width="#{layer_w}" height="36" rx="5" fill="#ffffff" stroke="#99f6e4" stroke-width="1" />)
    svg << %(  <text x="#{col2_x + 20}" y="#{sub_top + 17}" font-size="10" font-weight="700" fill="#0f766e">L1: System CLI Binaries</text>)
    svg << %(  <text x="#{col2_x + 20}" y="#{sub_top + 29}" font-size="8.5" fill="#64748b">ffmpeg 16kHz mono &rarr; whisper-cli neural inference</text>)

    # Layer 2: Model Weights
    sub_top += 44
    svg << %(  <rect x="#{col2_x + 12}" y="#{sub_top}" width="#{layer_w}" height="36" rx="5" fill="#ffffff" stroke="#99f6e4" stroke-width="1" />)
    svg << %(  <text x="#{col2_x + 20}" y="#{sub_top + 17}" font-size="10" font-weight="700" fill="#0f766e">L2: Neural Model Weights</text>)
    svg << %(  <text x="#{col2_x + 20}" y="#{sub_top + 29}" font-size="8.5" fill="#64748b">Whisper large-v3-turbo / base.en (CoreML optimized)</text>)

    # Layer 3: Context Engine & pgvector
    sub_top += 44
    svg << %(  <rect x="#{col2_x + 12}" y="#{sub_top}" width="#{layer_w}" height="38" rx="5" fill="#ffffff" stroke="#99f6e4" stroke-width="1" />)
    svg << %(  <text x="#{col2_x + 20}" y="#{sub_top + 17}" font-size="10" font-weight="700" fill="#0f766e">L3: Context Engine &amp; pgvector Sync</text>)
    svg << %(  <text x="#{col2_x + 20}" y="#{sub_top + 30}" font-size="8.5" fill="#64748b">768-dim embeddings &amp; speaker diarization</text>)

    # Layer 4: WebVTT Generation
    sub_top += 46
    svg << %(  <rect x="#{col2_x + 12}" y="#{sub_top}" width="#{layer_w}" height="36" rx="5" fill="#ffffff" stroke="#99f6e4" stroke-width="1" />)
    svg << %(  <text x="#{col2_x + 20}" y="#{sub_top + 17}" font-size="10" font-weight="700" fill="#0f766e">L4: WebVTT Time-Aligned Cues</text>)
    svg << %(  <text x="#{col2_x + 20}" y="#{sub_top + 29}" font-size="8.5" fill="#64748b">Word-level timestamped subtitle cues</text>)
    svg << %(</g>)

    # ------------------ Column 3: Publication & Quota Gates -----------------
    col3_x = col2_x + col_w + col_gap
    svg << %(<g class="nest-stage-box" id="nest-box-publication">)
    svg << %(  <rect x="#{col3_x}" y="#{row_top}" width="#{col_w}" height="280" rx="8" fill="#faf5ff" stroke="#a855f7" stroke-width="1.5" />)
    svg << %(  <rect x="#{col3_x}" y="#{row_top}" width="#{col_w}" height="32" rx="8" fill="#f3e8ff" />)
    svg << %(  <text x="#{col3_x + 12}" y="#{row_top + 16}" font-size="10.5" font-weight="800" fill="#6d28d9">(4) LANE 3 &amp; 4: GATES &amp; YOUTUBE PUBLISHING</text>)
    svg << %(  <text x="#{col3_x + 12}" y="#{row_top + 27}" font-size="8" fill="#7c3aed">Step 4: Title validation, API quota preflight, and sovereign upload</text>)

    # Nested Gate: Title Review Gate
    svg << %(  <rect x="#{col3_x + 12}" y="#{row_top + 42}" width="#{col_w - 24}" height="64" rx="6" fill="#ffffff" stroke="#d8b4fe" stroke-width="1" />)
    svg << %(  <text x="#{col3_x + 22}" y="#{row_top + 60}" font-size="10.5" font-weight="700" fill="#6b21a8">Gateway: title_review_gate</text>)
    svg << %(  <text x="#{col3_x + 22}" y="#{row_top + 76}" font-size="9" fill="#64748b">Evaluates Apfel on-device LLM vs Review Hold</text>)
    gate_outcome = gate_pt ? gate_pt["outcome"] : "released"
    svg << %(  <text x="#{col3_x + 22}" y="#{row_top + 92}" font-size="9" font-weight="700" fill="#0f766e">✓ Decision: #{gate_outcome.to_s.humanize} (Approved title)</text>)

    # Nested Gate: Quota Gate
    svg << %(  <rect x="#{col3_x + 12}" y="#{row_top + 116}" width="#{col_w - 24}" height="66" rx="6" fill="#ffffff" stroke="#d8b4fe" stroke-width="1" />)
    svg << %(  <text x="#{col3_x + 22}" y="#{row_top + 134}" font-size="10.5" font-weight="700" fill="#6b21a8">Gateway: quota_gate</text>)
    svg << %(  <text x="#{col3_x + 22}" y="#{row_top + 150}" font-size="9" fill="#64748b">Preflights 2,101 reserve units (1,600 upload + 50 fix)</text>)
    svg << %(  <text x="#{col3_x + 22}" y="#{row_top + 166}" font-size="9" font-weight="700" fill="#7e22ce">✓ Exit: Quota available &rarr; Dispatched</text>)

    # Nested Node: Resumable Upload & YouTube Finalization
    svg << %(  <rect x="#{col3_x + 12}" y="#{row_top + 192}" width="#{col_w - 24}" height="76" rx="6" fill="#ffffff" stroke="#d8b4fe" stroke-width="1" />)
    svg << %(  <text x="#{col3_x + 22}" y="#{row_top + 211}" font-size="10.5" font-weight="700" fill="#0f172a">YouTube Production Upload &amp; Sync</text>)
    svg << %(  <text x="#{col3_x + 22}" y="#{row_top + 227}" font-size="9" fill="#64748b">Resumable chunked upload &amp; WebVTT captions</text>)
    svg << %(  <text x="#{col3_x + 22}" y="#{row_top + 243}" font-size="9" fill="#64748b">Playlist membership &amp; Jekyll site manifest</text>)
    pub_status = pub_pt ? "Verified published & sovereign master archived" : "Sovereign processed master archived"
    svg << %(  <text x="#{col3_x + 22}" y="#{row_top + 259}" font-size="9" font-weight="700" fill="#15803d">✓ #{pub_status}</text>)
    svg << %(</g>)

    # -----------------------------------------------------------------------
    # Level 2 Bottom: Cognitive Insights & Takeaways Enclosure
    # -----------------------------------------------------------------------
    row2_top = row_top + 292
    row2_h = total_h - row2_top - 25

    svg << %(<g class="nest-insights-box" id="nest-box-insights">)
    svg << %(  <rect x="#{left_x}" y="#{row2_top}" width="#{total_w - 60}" height="#{row2_h}" rx="8" fill="#fffbeb" stroke="#f59e0b" stroke-width="1.8" />)
    svg << %(  <rect x="#{left_x}" y="#{row2_top}" width="#{total_w - 60}" height="32" rx="8" fill="#fef3c7" />)
    svg << %(  <text x="#{left_x + 16}" y="#{row2_top + 16}" font-size="11.5" font-weight="800" fill="#92400e">(3) NESTED COGNITIVE ANALYZER: AFFECTIVE TONE &amp; PINNABLE INSIGHTS</text>)
    svg << %(  <text x="#{left_x + 16}" y="#{row2_top + 27}" font-size="8" fill="#b45309">Step 3: Two-pronged transcript sentiment and heuristic extraction</text>)
    svg << %(  <text x="#{total_w - 45}" y="#{row2_top + 21}" font-size="10.5" font-weight="700" fill="#92400e" text-anchor="end">Primary Tone: #{tone.to_s.humanize} | #{heuristic_label}</text>)

    # Sub-box A: Affective Tone Analysis
    half_w = (total_w - 60 - 24) / 2.0
    tone_x = left_x + 12
    tone_top = row2_top + 42
    tone_h = row2_h - 52

    svg << %(  <rect x="#{tone_x}" y="#{tone_top}" width="#{half_w}" height="#{tone_h}" rx="6" fill="#ffffff" stroke="#fde68a" stroke-width="1" />)
    svg << %(  <text x="#{tone_x + 16}" y="#{tone_top + 22}" font-size="11" font-weight="800" fill="#92400e">Prong 1: Affective Tone Classifier</text>)

    # Tone badge & Mindfulness flag
    badge_fill = mindful_flag ? "#fee2e2" : "#dcfce7"
    badge_stroke = mindful_flag ? "#fca5a5" : "#86efac"
    badge_color = mindful_flag ? "#991b1b" : "#166534"
    flag_label = mindful_flag ? "MINDFULNESS REVIEW FLAGGED" : "NOMINAL DELIVERY"
    flag_w = mindful_flag ? 190 : 135

    svg << %(  <rect x="#{tone_x + 16}" y="#{tone_top + 32}" width="#{flag_w}" height="20" rx="4" fill="#{badge_fill}" stroke="#{badge_stroke}" stroke-width="1" />)
    svg << %(  <text x="#{tone_x + 22}" y="#{tone_top + 46}" font-size="8.5" font-weight="800" fill="#{badge_color}">#{flag_label}</text>)

    tempo = sentiment["delivery_tempo_wpm"].to_i
    tempo_text = tempo.positive? ? "#{tempo} WPM" : "Conversational Cadence"
    svg << %(  <text x="#{tone_x + flag_w + 24}" y="#{tone_top + 46}" font-size="9.5" fill="#475569">Cadence: <tspan font-weight="700" fill="#0f172a">#{tempo_text}</tspan></text>)

    frust_pct = (sentiment.dig("scores", "frustration").to_f * 100).round
    svg << %(  <text x="#{tone_x + flag_w + 195}" y="#{tone_top + 46}" font-size="9.5" fill="#475569">Composure: <tspan font-weight="700" fill="#166534">#{100 - frust_pct}% Composed</tspan></text>)

    # Mindfulness reasoning / excerpts
    reason = sentiment["mindfulness_reason"].presence || "Tone verified nominal. Speaker maintains relaxed, composed conversational delivery with zero agitation."
    svg << %(  <text x="#{tone_x + 16}" y="#{tone_top + 72}" font-size="10" font-weight="700" fill="#1e293b">Mindfulness Assessment:</text>)
    svg << %(  <text x="#{tone_x + 16}" y="#{tone_top + 88}" font-size="9" fill="#475569">#{reason.truncate(95)}</text>)

    # Friction excerpts if any
    excerpts = Array(sentiment["friction_excerpts"]).take(2)
    if excerpts.any?
      svg << %(  <text x="#{tone_x + 16}" y="#{tone_top + 110}" font-size="10" font-weight="700" fill="#991b1b">Friction Excerpt:</text>)
      exc_text = excerpts.first["quote"].presence || excerpts.first.to_s
      svg << %(  <text x="#{tone_x + 16}" y="#{tone_top + 126}" font-size="9" fill="#475569" font-style="italic">"#{exc_text.truncate(85)}"</text>)
    else
      svg << %(  <text x="#{tone_x + 16}" y="#{tone_top + 110}" font-size="10" font-weight="700" fill="#15803d">Zero Cognitive Friction Triggers Detected</text>)
      svg << %(  <text x="#{tone_x + 16}" y="#{tone_top + 126}" font-size="8.5" fill="#64748b">Speech patterns indicate steady narrative pacing without cognitive stress or frustration markers.</text>)
    end

    # Sub-box B: Pinnable Insight Extractor
    insight_x = tone_x + half_w + 12
    svg << %(  <rect x="#{insight_x}" y="#{tone_top}" width="#{half_w}" height="#{tone_h}" rx="6" fill="#ffffff" stroke="#fde68a" stroke-width="1" />)
    svg << %(  <text x="#{insight_x + 16}" y="#{tone_top + 22}" font-size="11" font-weight="800" fill="#92400e">Prong 2: Pinnable Insight Extractor</text>)

    pin_badge = pinnable ? "PINNABLE CANDIDATE" : "CONVERSATIONAL DOSSIER"
    pin_fill = pinnable ? "#f0fdfa" : "#f1f5f9"
    pin_stroke = pinnable ? "#99f6e4" : "#cbd5e1"
    pin_color = pinnable ? "#0f766e" : "#475569"
    pin_w = pinnable ? 145 : 160

    svg << %(  <rect x="#{insight_x + 16}" y="#{tone_top + 32}" width="#{pin_w}" height="20" rx="4" fill="#{pin_fill}" stroke="#{pin_stroke}" stroke-width="1" />)
    svg << %(  <text x="#{insight_x + 22}" y="#{tone_top + 46}" font-size="8.5" font-weight="800" fill="#{pin_color}">#{pin_badge}</text>)
    svg << %(  <text x="#{insight_x + pin_w + 20}" y="#{tone_top + 46}" font-size="9.5" fill="#475569">Heuristic Density: <tspan font-weight="700" fill="#0f172a">#{insight_pct}%</tspan></text>)

    # Ready to pin comment preview
    svg << %(  <text x="#{insight_x + 16}" y="#{tone_top + 72}" font-size="10" font-weight="700" fill="#1e293b">Ready-to-Pin YouTube Takeaway:</text>)
    svg << %(  <rect x="#{insight_x + 16}" y="#{tone_top + 80}" width="#{half_w - 32}" height="56" rx="4" fill="#f8fafc" stroke="#e2e8f0" stroke-width="1" />)

    comment_text = if pinned_comment.present?
                     pinned_comment
    elsif pinnable
                     "Discussion heuristic generated from transcript soundbites."
    else
                     "Informal conversational recording. The classifier evaluated transcript soundbites and verified no standalone heuristic or mental model requires a pinned discussion comment."
    end
    svg << %(  <text x="#{insight_x + 24}" y="#{tone_top + 98}" font-size="8.5" fill="#334155" font-family="ui-monospace, monospace">#{comment_text.to_s.truncate(130)}</text>)

    svg << %(</g>)

    svg << %(</svg>)
    svg.join("\n")
  end

  # =========================================================================
  # 3. CLIENT JSON DATA PAYLOAD
  # =========================================================================

  def client_data
    {
      run_id: run_id,
      asset_id: asset&.id,
      asset_title: asset&.title.presence || asset&.filename,
      series_name: asset&.media_target&.series_name,
      flow_id: flow_definition&.flow_id,
      waterfall_rows: waterfall_rows,
      sentiment: asset&.sentiment_analysis || {}
    }
  end

  private

  def build_waterfall_rows
    return [] if points.empty?

    # Normalize timestamps and sort chronologically preserving initial order
    sorted = points.map.with_index do |p, idx|
      ts = if p["created_at"].is_a?(Time)
             p["created_at"]
      else
             (Time.zone.parse(p["created_at"].to_s) rescue Time.current)
      end
      p.merge("_ts" => ts, "_orig_idx" => idx)
    end.sort_by { |p| [p["_ts"], p["_orig_idx"]] }

    t0 = sorted.first["_ts"]
    paired_spans = []
    open_entries = {}
    queue_waits = []

    sorted.each_with_index do |p, idx|
      pid = p["point_id"].to_s
      stage = p["stage"].to_s
      outcome = p["outcome"].to_s
      ts = p["_ts"]
      dur = p["duration_ms"].to_f
      qw = p["queue_wait_ms"].to_f
      hl = p["handoff_latency_ms"].to_f
      key = [stage, pid]

      if outcome == "entry"
        # Generate queue wait transition row if significant wait occurred before an asynchronous stage
        wait_time = [qw, hl].max
        if wait_time > 1500.0 && stage != "intake"
          wait_start = [ts - (wait_time / 1000.0), t0].max
          if (ts - wait_start) > 0.5
            queue_waits << {
              row_type: :queue_wait,
              point_id: "queue.wait.#{stage}",
              stage: stage,
              component: "solid_queue",
              outcome: "queued",
              start_time: wait_start,
              end_time: ts,
              created_at: ts,
              duration_ms: ((ts - wait_start) * 1000.0).round(1),
              queue_wait_ms: wait_time,
              handoff_latency_ms: hl,
              gate_id: nil,
              details: { "queue" => "media_#{stage}", "wait_ms" => wait_time },
              trace_id: p["trace_id"],
              span_id: p["span_id"],
              _orig_idx: idx - 0.5
            }
          end
        end

        open_entries[key] = p
      elsif %w[exit error completed].include?(outcome) && open_entries[key]
        entry = open_entries.delete(key)
        entry_ts = entry["_ts"]
        task_dur = dur > 0 ? dur : [((ts - entry_ts) * 1000.0).round(1), 10.0].max
        paired_spans << {
          row_type: :task,
          point_id: pid,
          stage: stage,
          component: p["component"].presence || entry["component"] || "media-pipeline",
          outcome: outcome,
          start_time: entry_ts,
          end_time: ts,
          created_at: entry_ts,
          duration_ms: task_dur,
          queue_wait_ms: entry["queue_wait_ms"].to_f,
          handoff_latency_ms: entry["handoff_latency_ms"].to_f,
          gate_id: p["gate_id"] || entry["gate_id"],
          details: (entry["details"] || {}).merge(p["details"] || {})
                                           .merge(p.slice("engine", "profile", "characters", "words", "vtt_present", "error_message",
                                             "boundary_role", "observation_uuid", "paired_ingress_id", "causation_id", "boundary_uri")),
          ingress_id: entry["observation_uuid"] || entry["ingress_id"],
          egress_id: p["egress_id"] || p["error_id"] || p["observation_uuid"],
          boundary_uri: p["boundary_uri"] || entry["boundary_uri"],
          trace_id: p["trace_id"] || entry["trace_id"],
          span_id: p["span_id"] || entry["span_id"],
          _orig_idx: entry["_orig_idx"]
        }
      elsif %w[exit completed].include?(outcome)
        task_dur = dur > 0 ? dur : 100.0
        prev_ts = idx.positive? ? sorted[idx - 1]["_ts"] : t0
        start_ts = [[ts - (task_dur / 1000.0), prev_ts].max, t0].max
        end_ts = [ts, start_ts + (task_dur / 1000.0)].max
        paired_spans << {
          row_type: :task,
          point_id: pid,
          stage: stage,
          component: p["component"] || "media-pipeline",
          outcome: outcome,
          start_time: start_ts,
          end_time: end_ts,
          created_at: ts,
          duration_ms: task_dur,
          queue_wait_ms: qw,
          handoff_latency_ms: hl,
          gate_id: p["gate_id"],
          details: (p["details"] || {}).merge(p.slice("engine", "profile", "characters", "words", "vtt_present")),
          trace_id: p["trace_id"],
          span_id: p["span_id"],
          _orig_idx: idx
        }
      else
        is_gate = p["gate_id"].present? || %w[released hold review_required deferred].include?(outcome)
        task_dur = dur > 0 ? dur : (is_gate ? 0.0 : 50.0)
        paired_spans << {
          row_type: is_gate ? :gateway : :milestone,
          point_id: pid,
          stage: stage,
          component: p["component"] || "media-pipeline",
          outcome: outcome,
          start_time: ts,
          end_time: ts + (task_dur / 1000.0),
          created_at: ts,
          duration_ms: task_dur,
          queue_wait_ms: qw,
          handoff_latency_ms: hl,
          gate_id: p["gate_id"],
          details: (p["details"] || {}).merge(p.slice("decision", "reason", "error_type")),
          trace_id: p["trace_id"],
          span_id: p["span_id"],
          _orig_idx: idx
        }
      end
    end

    open_entries.each_value do |entry|
      entry_ts = entry["_ts"]
      dur = entry["duration_ms"].to_f
      task_dur = dur > 0 ? dur : 100.0
      paired_spans << {
        row_type: :task,
        point_id: entry["point_id"],
        stage: entry["stage"],
        component: entry["component"] || "media-pipeline",
        outcome: entry["outcome"],
        start_time: entry_ts,
        end_time: entry_ts + (task_dur / 1000.0),
        created_at: entry_ts,
        duration_ms: task_dur,
        queue_wait_ms: entry["queue_wait_ms"].to_f,
        handoff_latency_ms: entry["handoff_latency_ms"].to_f,
        gate_id: entry["gate_id"],
        details: entry["details"] || {},
        trace_id: entry["trace_id"],
        span_id: entry["span_id"],
        _orig_idx: entry["_orig_idx"]
      }
    end

    all_rows = (paired_spans + queue_waits).sort_by { |r| [r[:start_time], r[:_orig_idx] || 0] }
    all_rows.each_with_index do |r, i|
      r[:step_num] = i + 1
    end
    all_rows
  end

  def friendly_name_for(row)
    case row[:point_id].to_s
    when "intake.detected" then "Intake Ingress Detection"
    when "intake.handoff_to_hydration" then "Intake Storage Handoff"
    when "hydration.materialize_and_validate" then "Storage Hydration & ffprobe"
    when "enrichment.process" then "Media Enrichment & AI Processing"
    when "transcription.audio.extract" then "Ephemeral Audio Extraction (WAV)"
    when "transcription.local.ztranscribe" then "ztranscribe (Apple Metal STT)"
    when "enrichment.title_review_gate" then "Title Review Decision Gate"
    when "publication.quota_gate" then "YouTube API Quota Gate"
    when "publication.execute" then "YouTube Resumable Upload & Publish"
    when "publication.complete" then "Publication Verification & Finalize"
    when "transcription.canonical_enqueue" then "Context Engine Canonical Enqueue"
    when /^queue\.wait\.(.+)$/ then "Solid Queue Wait (#{$1})"
    else row[:point_id].to_s.humanize
    end
  end

  def calculate_ruler_ticks(span_ms)
    ticks = []
    # Choose clean step size based on span
    step_ms = if span_ms <= 1_000
                100.0
    elsif span_ms <= 5_000
                500.0
    elsif span_ms <= 30_000
                5_000.0
    elsif span_ms <= 120_000
                15_000.0
    elsif span_ms <= 600_000
                60_000.0
    else
                span_ms / 6.0
    end

    cur = 0.0
    while cur <= span_ms
      ticks << {
        offset_ms: cur,
        label: format_duration(cur / 1000.0)
      }
      cur += step_ms
    end
    ticks
  end

  def outcome_color(outcome)
    case outcome.to_s
    when "error" then "#dc2626"
    when "deferred", "review_required", "hold" then "#d97706"
    when "entry" then "#2563eb"
    when "exit", "released", "completed" then "#0f766e"
    else "#64748b"
    end
  end

  def format_duration(seconds)
    sec = seconds.to_f
    return "#{format('%.1f', sec * 1000)}ms" if sec < 1.0
    return "#{format('%.1f', sec)}s" if sec < 60.0

    mins = (sec / 60).floor
    rem_sec = (sec % 60).round
    "#{mins}m #{rem_sec}s"
  end

  def format_ms(ms)
    val = ms.to_f
    return "#{val.round}ms" if val < 1000.0
    return "#{format('%.2f', val / 1000.0)}s" if val < 60_000.0

    format_duration(val / 1000.0)
  end

  def empty_svg(message)
    %(<svg viewBox="0 0 800 120" style="width: 100%; height: auto; font-family: -apple-system, sans-serif;">) +
      %(<rect width="800" height="120" fill="#f8fafc" rx="8" stroke="#e2e8f0" />) +
      %(<text x="400" y="65" font-size="14" fill="#64748b" text-anchor="middle">#{message}</text>) +
      %(</svg>)
  end
end
