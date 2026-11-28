# frozen_string_literal: true

require "fileutils"
require "open3"
require "tempfile"
require "yaml"

# Generates interactive Markmap episode chapter & topic mind maps from
# canonical MediaAsset metadata, tags, lessons learned, companion-talk
# mappings, and WebVTT transcript timeline segments.
class EpisodeMindmapExporter
  COMPANION_TALKS_PATH = "config/sound_above_companion_talks.yml"

  class ExportError < StandardError; end

  Result = Data.define(:format, :output_path, :node_count)

  def self.render_markdown(asset)
    new.render_markdown(asset)
  end

  def self.export_markdown(asset:, output_path:)
    new.export_markdown(asset: asset, output_path: output_path)
  end

  def self.export_html(asset:, output_path:, markmap_bin: nil)
    new.export_html(asset: asset, output_path: output_path, markmap_bin: markmap_bin)
  end

  def render_markdown(asset)
    title = asset.title.presence || asset.filename
    lines = []
    lines << "---"
    lines << "markmap:"
    lines << "  colorFreezeLevel: 2"
    lines << "  maxWidth: 320"
    lines << "---"
    lines << ""
    lines << "# #{sanitize_heading(title)}"
    lines << ""

    lines << "## Provenance & Status"
    lines << "- Asset ID: ##{asset.id}"
    lines << "- Series: #{asset.media_target&.series_name || "Unknown"}"
    lines << "- Status: #{asset.status}"
    lines << "- YouTube: https://www.youtube.com/watch?v=#{asset.video_id}" if asset.video_id.present?
    if (grade = asset.sidecar_data.is_a?(Hash) ? asset.sidecar_data["auto_grade"] : nil)
      score = grade.dig("overall", "score")
      lufs = grade.dig("audio", "integrated_lufs")
      lines << "- AV Grade: #{score}#{lufs ? " (#{lufs} LUFS)" : ""}" if score.present?
    end
    lines << ""

    if (companion = find_companion_talk(asset))
      lines << "## Companion Talk"
      lines << "- Speaker: #{companion["speaker"]}"
      lines << "- Event: #{companion["conference"]} #{companion["year"]}"
      lines << "- Mapping Status: #{companion["confidence"]}"
      lines << "- Talk: #{companion["talk_title"]}" if companion["talk_title"].present?
      lines << ""
    end

    tags = Array(asset.tags).map(&:to_s).map(&:strip).reject(&:empty?).uniq.first(12)
    if tags.any?
      lines << "## Topics & Tags"
      tags.each { |tag| lines << "- #{sanitize_heading(tag)}" }
      lines << ""
    end

    lessons = asset.lessons_learned.to_s.lines.map(&:strip).reject(&:empty?).first(8)
    if lessons.any?
      lines << "## Key Takeaways"
      lessons.each { |lesson| lines << "- #{sanitize_heading(lesson.sub(/\A[-*]\s+/, ""))}" }
      lines << ""
    end

    segments = extract_timeline_segments(asset)
    if segments.any?
      lines << "## Transcript Chapters"
      segments.each do |segment|
        lines << "### #{segment[:label]}"
        segment[:highlights].each do |highlight|
          lines << "- #{sanitize_heading(highlight)}"
        end
      end
      lines << ""
    end

    "#{lines.join("\n")}\n"
  end

  def export_markdown(asset:, output_path:)
    md = render_markdown(asset)
    FileUtils.mkdir_p(File.dirname(output_path))
    File.write(output_path, md)
    Result.new(format: "md", output_path: output_path.to_s, node_count: count_nodes(md))
  end

  def export_html(asset:, output_path:, markmap_bin: nil)
    bin = resolve_markmap_bin(markmap_bin)
    raise ExportError, "markmap-cli not found (run `npm install` to install local node_modules/.bin/markmap)" unless bin

    md = render_markdown(asset)
    FileUtils.mkdir_p(File.dirname(output_path))

    Tempfile.create(["mindmap-", ".md"]) do |file|
      file.write(md)
      file.flush

      _stdout, stderr, status = Open3.capture3(
        bin,
        "--no-open",
        "-o", output_path.to_s,
        file.path
      )
      raise ExportError, "markmap-cli failed: #{stderr.strip}" unless status.success?
    end

    Result.new(format: "html", output_path: output_path.to_s, node_count: count_nodes(md))
  end

  private

  def extract_timeline_segments(asset, max_segments: 8)
    turns = TranscriptMonographExporter.parse_turns(asset)
    return [] if turns.empty?

    chunk_size = [(turns.size.to_f / max_segments).ceil, 1].max
    turns.each_slice(chunk_size).each_with_index.map do |slice, idx|
      first_ts = slice.first["timestamp"] || "Part #{idx + 1}"
      highlights = slice.first(3).map do |turn|
        snippet = turn["text"].to_s.strip
        snippet = "#{snippet[0, 110]}..." if snippet.length > 110
        turn["speaker"] ? "#{turn["speaker"]}: #{snippet}" : snippet
      end
      { label: first_ts, highlights: highlights }
    end
  end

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

  def resolve_markmap_bin(override = nil)
    return override if override.present? && File.executable?(override.to_s)

    candidates = [
      ENV["MARKMAP_BIN"],
      Rails.root.join("node_modules/.bin/markmap").to_s,
      "/opt/homebrew/bin/markmap",
      "/usr/local/bin/markmap"
    ].compact

    found = candidates.find { |path| File.executable?(path) }
    return found if found

    stdout, _stderr, status = Open3.capture3("which", "markmap")
    status.success? ? stdout.strip.presence : nil
  rescue StandardError
    nil
  end

  def count_nodes(markdown)
    markdown.lines.count { |l| l.match?(/\A(\#{1,6}\s+|- )/) }
  end

  def sanitize_heading(text)
    text.to_s.tr("\r\n", " ").squeeze(" ").strip
  end
end
