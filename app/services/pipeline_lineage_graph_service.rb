# frozen_string_literal: true

require "open3"
require "yaml"

# Dynamically renders Graphviz (DOT) asset provenance DAGs and batch queue
# state graphs from PostgreSQL catalog records, MediaAssetEvent logs, and
# companion-talk mappings. Runs off the hot media-processing lanes.
class PipelineLineageGraphService
  COMPANION_TALKS_PATH = "config/sound_above_companion_talks.yml"

  STATUS_COLORS = {
    "staged" => "#e2e8f0",
    "hydrating" => "#dbeafe",
    "pending" => "#e0f2fe",
    "enriching" => "#ede9fe",
    "processing" => "#ede9fe",
    "enriched" => "#fef3c7",
    "publishing" => "#ffedd5",
    "uploaded" => "#d1fae5",
    "processed" => "#dcfce7",
    "blocked" => "#fde68a",
    "failed" => "#fee2e2",
    "duplicate" => "#f1f5f9",
    "canceled" => "#f1f5f9"
  }.freeze

  def self.for_asset(asset)
    new.asset_dot(asset)
  end

  def self.for_batch(target_slug: nil, limit: 40)
    new.batch_dot(target_slug: target_slug, limit: limit)
  end

  def self.render_svg(dot_source, dot_bin: nil)
    bin = resolve_dot_bin(dot_bin)
    raise "Graphviz 'dot' binary not found in PATH" unless bin

    stdout, stderr, status = Open3.capture3(bin, "-Tsvg", stdin_data: dot_source)
    raise "Graphviz dot failed: #{stderr.strip}" unless status.success?

    stdout
  end

  def self.resolve_dot_bin(override = nil)
    return override if override.present? && File.executable?(override.to_s)

    candidates = [
      ENV["DOT_BIN"],
      "/opt/homebrew/bin/dot",
      "/usr/local/bin/dot",
      "/usr/bin/dot"
    ].compact

    found = candidates.find { |path| File.executable?(path) }
    return found if found

    stdout, _stderr, status = Open3.capture3("which", "dot")
    status.success? ? stdout.strip.presence : nil
  rescue StandardError
    nil
  end

  def asset_dot(asset)
    lines = []
    lines << "digraph asset_lineage_#{asset.id} {"
    lines << "  rankdir=LR;"
    lines << '  graph [fontname="Helvetica", fontsize=11, pad="0.3", bgcolor="white"];'
    lines << '  node  [fontname="Helvetica", fontsize=10, shape=box, style="rounded,filled", color="#334155"];'
    lines << '  edge  [fontname="Helvetica", fontsize=9, color="#64748b"];'
    lines << ""

    target_slug = asset.media_target&.slug || "unknown-target"
    lines << %(  target [label=#{dot_quote("Series Target\n#{target_slug}")}, fillcolor="#f8fafc"];)
    lines << %(  source [label=#{dot_quote("Source Media\n#{asset.filename}")}, fillcolor="#e0f2fe"];)
    lines << "  target -> source [label=\"ingests\"];"

    sha = asset.sidecar_data&.dig("content_sha256") || asset.sidecar_data&.dig("sha256")
    if sha.present?
      lines << %(  identity [label=#{dot_quote("Content Identity\nsha256:#{sha[0, 12]}")}, shape=hexagon, fillcolor="#f1f5f9"];)
      lines << "  source -> identity [label=\"hashed\"];"
      parent_node = "identity"
    else
      parent_node = "source"
    end

    asset_fill = STATUS_COLORS.fetch(asset.status.to_s, "#ffffff")
    asset_label = [
      "MediaAsset ##{asset.id}",
      asset.title.presence || asset.filename,
      "status: #{asset.status}"
    ]
    auto_grade = asset.sidecar_data&.dig("auto_grade")
    if auto_grade.is_a?(Hash) && auto_grade.dig("overall", "score").present?
      lufs = auto_grade.dig("audio", "integrated_lufs")
      grade_line = "AV grade: #{auto_grade.dig("overall", "score")}"
      grade_line = "#{grade_line} (#{lufs} LUFS)" if lufs
      asset_label << grade_line
    end

    lines << %(  asset_#{asset.id} [label=#{dot_quote(asset_label.join("\n"))}, fillcolor=#{dot_quote(asset_fill)}, penwidth=2];)
    lines << "  #{parent_node} -> asset_#{asset.id};"

    if asset.duplicate_of_id.present?
      lines << %(  canonical_#{asset.duplicate_of_id} [label=#{dot_quote("Canonical Asset ##{asset.duplicate_of_id}")}, fillcolor="#dcfce7"];)
      lines << "  asset_#{asset.id} -> canonical_#{asset.duplicate_of_id} [label=\"duplicate_of\", style=dashed, color=\"#d97706\"];"
    end

    if asset.editorial_review.present?
      review = asset.editorial_review
      rev_label = "Editorial Review\nstatus: #{review.status}"
      rev_fill = review.status.to_s == "approved" ? "#dcfce7" : "#fef3c7"
      lines << %(  review [label=#{dot_quote(rev_label)}, shape=diamond, fillcolor=#{dot_quote(rev_fill)}];)
      lines << "  asset_#{asset.id} -> review [label=\"gated_by\"];"
    end

    if asset.video_id.present?
      yt_label = "YouTube Video\n#{asset.video_id}"
      yt_label = "#{yt_label}\nprivacy: #{asset.privacy}" if asset.privacy.present?
      lines << %(  youtube [label=#{dot_quote(yt_label)}, fillcolor="#dcfce7", color="#15803d"];)
      lines << "  asset_#{asset.id} -> youtube [label=\"published\"];"
    end

    companion = find_companion_talk(asset)
    if companion
      comp_label = [
        "Companion Talk Mapping",
        "#{companion["speaker"]} (#{companion["conference"]} #{companion["year"]})",
        "confidence: #{companion["confidence"]}"
      ].join("\n")
      lines << %(  companion [label=#{dot_quote(comp_label)}, fillcolor="#ede9fe", color="#6d28d9"];)
      lines << "  asset_#{asset.id} -> companion [label=\"companion_talk\", style=dashed];"
    end

    events = asset.media_asset_events.to_a.last(8)
    if events.any?
      lines << ""
      lines << "  subgraph cluster_events {"
      lines << '    label="Recent Lifecycle Events";'
      lines << '    style="rounded,dashed";'
      lines << '    color="#94a3b8";'
      prev_evt = nil
      events.each_with_index do |evt, idx|
        evt_id = "evt_#{idx}"
        evt_label = "#{evt.event_type}\n#{evt.created_at&.utc&.strftime("%Y-%m-%d %H:%M")}"
        lines << %(    #{evt_id} [label=#{dot_quote(evt_label)}, fillcolor="#f8fafc"];)
        lines << "    #{prev_evt} -> #{evt_id};" if prev_evt
        prev_evt = evt_id
      end
      lines << "  }"
      lines << "  asset_#{asset.id} -> evt_0 [style=dotted, label=\"audit\"];"
    end

    lines << "}"
    "#{lines.join("\n")}\n"
  end

  def batch_dot(target_slug: nil, limit: 40)
    scope = MediaAsset.includes(:media_target).order(updated_at: :desc)
    if target_slug.present?
      scope = scope.joins(:media_target).where(media_targets: { slug: target_slug.to_s })
    end

    assets = scope.limit(limit.to_i.clamp(1, 200)).to_a
    counts_by_status = assets.group_by(&:status).transform_values(&:size)

    lines = []
    lines << "digraph pipeline_batch_state {"
    lines << "  rankdir=TB;"
    lines << '  graph [fontname="Helvetica", fontsize=11, pad="0.3", bgcolor="white"];'
    lines << '  node  [fontname="Helvetica", fontsize=10, shape=box, style="rounded,filled", color="#334155"];'
    lines << '  edge  [fontname="Helvetica", fontsize=9, color="#64748b"];'
    lines << ""

    root_label = target_slug.present? ? "Batch Queue Snapshot\ntarget: #{target_slug}" : "Batch Queue Snapshot\nall targets"
    lines << %(  root [label=#{dot_quote("#{root_label}\nassets sampled: #{assets.size}")}, fillcolor="#f8fafc", penwidth=2];)

    counts_by_status.sort.each do |status, count|
      status_node = "state_#{sanitize_id(status)}"
      fill = STATUS_COLORS.fetch(status.to_s, "#ffffff")
      lines << %(  #{status_node} [label=#{dot_quote("#{status}\n(#{count})")}, fillcolor=#{dot_quote(fill)}];)
      lines << "  root -> #{status_node};"

      assets.select { |a| a.status == status }.first(6).each do |asset|
        aid = "asset_#{asset.id}"
        short_name = (asset.title.presence || asset.filename).to_s[0, 36]
        lines << %(  #{aid} [label=#{dot_quote("##{asset.id}: #{short_name}")}, fillcolor="#ffffff"];)
        lines << "  #{status_node} -> #{aid};"
      end
    end

    lines << "}"
    "#{lines.join("\n")}\n"
  end

  private

  def find_companion_talk(asset)
    path = Rails.root.join(COMPANION_TALKS_PATH)
    return nil unless File.file?(path)

    data = YAML.safe_load_file(path, aliases: false)
    Array(data["mappings"]).find do |entry|
      entry["interview_asset_id"].to_i == asset.id ||
        (asset.video_id.present? && entry["interview_video_id"].to_s == asset.video_id.to_s)
    end
  rescue StandardError
    nil
  end

  def sanitize_id(raw)
    raw.to_s.gsub(/[^A-Za-z0-9_]/, "_")
  end

  def dot_quote(value)
    escaped = value.to_s.gsub("\\", "\\\\").gsub('"', '\"').gsub("\n", "\\n")
    %("#{escaped}")
  end
end
