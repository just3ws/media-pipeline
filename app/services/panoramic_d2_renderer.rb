# frozen_string_literal: true

require "fileutils"
require "open3"

# Generates deterministic D2 (d2lang) topology diagrams from declarative
# PanoramicFlowDefinition YAML specs in config/panoramic_flows/ and compiles
# them to SVGs off the hot media-processing path.
class PanoramicD2Renderer
  DEFAULT_FLOW_IDS = %w[media-publication.v3 ztranscribe.v1].freeze
  DEFAULT_OUTPUT_DIR = "docs/diagrams"

  Result = Data.define(:flow_id, :d2_path, :svg_path, :compiled, :error)

  def self.render(flow_definition)
    new(flow_definition).to_d2
  end

  def self.compile_all!(flow_ids: DEFAULT_FLOW_IDS, output_dir: Rails.root.join(DEFAULT_OUTPUT_DIR), compile_svg: true, d2_bin: nil)
    out_dir = Pathname.new(output_dir.to_s)
    FileUtils.mkdir_p(out_dir)
    resolved_d2 = compile_svg ? resolve_d2_bin(d2_bin) : nil

    Array(flow_ids).map do |flow_id|
      definition = PanoramicFlowRegistry.fetch(flow_id)
      d2_source = render(definition)
      d2_path = out_dir.join("#{flow_id}.d2")
      svg_path = out_dir.join("#{flow_id}.svg")
      File.write(d2_path, d2_source)

      if !compile_svg
        Result.new(flow_id: flow_id, d2_path: d2_path.to_s, svg_path: nil, compiled: false, error: nil)
      elsif resolved_d2.nil?
        Result.new(flow_id: flow_id, d2_path: d2_path.to_s, svg_path: nil, compiled: false, error: "d2 binary not found in PATH")
      else
        compile_svg_file(flow_id: flow_id, d2_bin: resolved_d2, d2_path: d2_path, svg_path: svg_path)
      end
    end
  end

  def self.check_freshness(flow_ids: DEFAULT_FLOW_IDS, output_dir: Rails.root.join(DEFAULT_OUTPUT_DIR))
    out_dir = Pathname.new(output_dir.to_s)
    drifted = []

    Array(flow_ids).each do |flow_id|
      definition = PanoramicFlowRegistry.fetch(flow_id)
      expected = render(definition)
      d2_path = out_dir.join("#{flow_id}.d2")
      if !File.file?(d2_path) || File.read(d2_path) != expected
        drifted << d2_path.to_s
      end
    end

    drifted
  end

  def self.resolve_d2_bin(override = nil)
    return override if override.present? && File.executable?(override.to_s)

    candidates = [
      ENV["D2_BIN"],
      "/opt/homebrew/bin/d2",
      "/usr/local/bin/d2"
    ].compact

    found = candidates.find { |path| File.executable?(path) }
    return found if found

    stdout, _stderr, status = Open3.capture3("which", "d2")
    status.success? ? stdout.strip.presence : nil
  rescue StandardError
    nil
  end

  def self.compile_svg_file(flow_id:, d2_bin:, d2_path:, svg_path:)
    _stdout, stderr, status = Open3.capture3(
      d2_bin,
      "--layout=elk",
      "--pad=24",
      d2_path.to_s,
      svg_path.to_s
    )

    if status.success? && File.file?(svg_path)
      Result.new(flow_id: flow_id, d2_path: d2_path.to_s, svg_path: svg_path.to_s, compiled: true, error: nil)
    else
      # Fallback to default dagre layout if elk is unavailable in a minimal d2 build
      _out2, err2, status2 = Open3.capture3(d2_bin, "--pad=24", d2_path.to_s, svg_path.to_s)
      if status2.success? && File.file?(svg_path)
        Result.new(flow_id: flow_id, d2_path: d2_path.to_s, svg_path: svg_path.to_s, compiled: true, error: nil)
      else
        Result.new(
          flow_id: flow_id,
          d2_path: d2_path.to_s,
          svg_path: nil,
          compiled: false,
          error: (err2.presence || stderr).to_s.strip
        )
      end
    end
  end

  attr_reader :flow_definition

  def initialize(flow_definition)
    @flow_definition = flow_definition
  end

  def to_d2
    lines = []
    lines << "# Generated from config/panoramic_flows/#{flow_definition.flow_id}.yml"
    lines << "# Regenerate with: bin/mp diagrams build"
    lines << ""
    lines << "direction: right"
    lines << ""
    lines << "title: #{d2_quote(flow_definition.name)} {"
    lines << "  near: top-center"
    lines << "  shape: text"
    lines << "  style.font-size: 20"
    lines << "  style.bold: true"
    lines << "}"
    lines << ""

    stage_map = ordered_stages
    node_stage_lookup = {}

    stage_map.each do |stage_id, stage_label|
      stage_nodes = flow_definition.nodes.select { |n| (n["stage"] || "unassigned").to_s == stage_id }
      next if stage_nodes.empty?

      lines << "#{sanitize_id(stage_id)}: #{d2_quote(stage_label)} {"
      lines << "  style.fill: \"#f8fafc\""
      lines << "  style.stroke: \"#cbd5e1\""
      lines << "  style.border-radius: 8"

      stage_nodes.each do |node|
        node_id = sanitize_id(node.fetch("id"))
        node_stage_lookup[node.fetch("id").to_s] = "#{sanitize_id(stage_id)}.#{node_id}"
        lines.concat(render_node(node, node_id))
      end

      lines << "}"
      lines << ""
    end

    lines << "# Workflow transitions"
    flow_definition.flows.each do |flow|
      source = node_stage_lookup[flow.fetch("from").to_s]
      target = node_stage_lookup[flow.fetch("to").to_s]
      next unless source && target

      lines.concat(render_edge(source, target, flow["condition"]))
    end

    "#{lines.join("\n")}\n"
  end

  private

  def ordered_stages
    stages = flow_definition.stages.map { |id, label| [id.to_s, label.to_s] }
    known_ids = stages.map(&:first)

    flow_definition.nodes.each do |node|
      sid = (node["stage"] || "unassigned").to_s
      next if known_ids.include?(sid)

      known_ids << sid
      stages << [sid, sid.tr("_-", " ").split.map(&:capitalize).join(" ")]
    end

    stages
  end

  def render_node(node, node_id)
    label = format_node_label(node)
    style = style_for_node(node)

    out = []
    out << "  #{node_id}: #{d2_quote(label)} {"
    out << "    shape: #{style[:shape]}"
    out << "    style.fill: #{d2_quote(style[:fill])}"
    out << "    style.stroke: #{d2_quote(style[:stroke])}"
    out << "    style.font-color: #{d2_quote(style[:font_color])}"
    out << "    style.double-border: true" if node["call_activity"]
    out << "    tooltip: #{d2_quote(node["description"].to_s)}" if node["description"].present?
    out << "  }"
    out
  end

  def render_edge(source, target, condition)
    cond = condition.to_s.strip
    if cond.empty?
      return ["#{source} -> #{target}"]
    end

    is_error = cond.start_with?("error:")
    clean_label = cond.sub(/\A(error|exit):\s*/i, "")

    if is_error
      [
        "#{source} -> #{target}: #{d2_quote(clean_label)} {",
        "  style.stroke: \"#dc2626\"",
        "  style.stroke-dash: 4",
        "  style.font-color: \"#b91c1c\"",
        "}"
      ]
    else
      [
        "#{source} -> #{target}: #{d2_quote(clean_label)} {",
        "  style.stroke: \"#0f766e\"",
        "  style.font-color: \"#0f766e\"",
        "}"
      ]
    end
  end

  def format_node_label(node)
    name = node.fetch("name").to_s
    service = node["service_task"].to_s.strip
    return name if service.empty? || node["kind"] == "gateway"

    "#{name}\\n[#{service}]"
  end

  def style_for_node(node)
    case node["kind"].to_s
    when "startEvent"
      { shape: "oval", fill: "#dcfce7", stroke: "#15803d", font_color: "#14532d" }
    when "gateway"
      { shape: "diamond", fill: "#fef3c7", stroke: "#d97706", font_color: "#78350f" }
    when "endEvent"
      if error_or_hold_end_event?(node)
        { shape: "oval", fill: "#fee2e2", stroke: "#dc2626", font_color: "#7f1d1d" }
      else
        { shape: "oval", fill: "#e0f2fe", stroke: "#0369a1", font_color: "#0c4a6e" }
      end
    else
      if node["call_activity"]
        { shape: "rectangle", fill: "#ede9fe", stroke: "#6d28d9", font_color: "#4c1d95" }
      else
        { shape: "rectangle", fill: "#ffffff", stroke: "#334155", font_color: "#0f172a" }
      end
    end
  end

  def error_or_hold_end_event?(node)
    id = node["id"].to_s
    id.include?("error") || id.include?("hold") || id.include?("cancel") ||
      id.include?("interrupt") || id.include?("duplicate") || id.include?("noop")
  end

  def sanitize_id(raw)
    raw.to_s.gsub(/[^A-Za-z0-9_]/, "_")
  end

  def d2_quote(value)
    escaped = value.to_s.gsub("\\", "\\\\").gsub('"', '\"').gsub("\\n", "\\n")
    %("#{escaped}")
  end
end
