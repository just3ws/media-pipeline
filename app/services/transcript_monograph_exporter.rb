# frozen_string_literal: true

require "fileutils"
require "json"
require "open3"
require "tempfile"
require "yaml"

# Compiles canonical (non-quarantined) MediaAsset transcripts and show notes
# into Markdown, print-grade Typst PDFs, and Pandoc EPUB3 monographs.
# Strictly excludes quarantined or unapproved AI-synthesized drafts.
class TranscriptMonographExporter
  TYPST_TEMPLATE = "templates/typst/transcript.typ"
  COMPANION_TALKS_PATH = "config/sound_above_companion_talks.yml"
  SPEAKER_PREFIX_REGEX = /\A([A-Z][A-Za-z0-9 ._-]{0,24}):\s+(.+)\z/
  EXCLUDED_STATUSES = %w[blocked failed corrupt duplicate canceled].freeze

  class ExportError < StandardError; end

  Result = Data.define(:format, :output_path, :entry_count, :skipped_ids)

  def self.export_pdf(assets:, title:, output_path:, series: nil, typst_bin: nil)
    new.export_pdf(assets: assets, title: title, output_path: output_path, series: series, typst_bin: typst_bin)
  end

  def self.export_epub(assets:, title:, output_path:, series: nil, pandoc_bin: nil)
    new.export_epub(assets: assets, title: title, output_path: output_path, series: series, pandoc_bin: pandoc_bin)
  end

  def self.export_markdown(assets:, title:, output_path:, series: nil)
    new.export_markdown(assets: assets, title: title, output_path: output_path, series: series)
  end

  def self.canonical_eligible?(asset)
    return false if asset.nil?
    return false if EXCLUDED_STATUSES.include?(asset.status.to_s)
    return false if quarantined_synthetic_draft?(asset)
    return false if asset.transcript_vtt.to_s.strip.empty? && asset.transcript_text.to_s.strip.empty?

    true
  end

  def self.quarantined_synthetic_draft?(asset)
    sidecar = asset.sidecar_data.is_a?(Hash) ? asset.sidecar_data : {}
    return true if sidecar["quarantined"] == true
    return true if sidecar["episode_package"].present? && asset.status.to_s != "processed"

    false
  end

  def self.parse_turns(asset)
    vtt = asset.transcript_vtt.to_s.strip
    if vtt.present?
      parse_vtt_turns(vtt)
    else
      parse_plain_text_turns(asset.transcript_text.to_s)
    end
  end

  def self.parse_vtt_turns(vtt)
    blocks = vtt.gsub("\r\n", "\n").split(/\n{2,}/)
    raw_cues = []

    blocks.each do |block|
      lines = block.lines.map(&:strip).reject(&:empty?)
      next if lines.empty? || lines.first.start_with?("WEBVTT", "NOTE", "STYLE")

      ts_idx = lines.index { |l| l.include?("-->") }
      next unless ts_idx

      timestamp = lines[ts_idx].split("-->").first.to_s.strip.sub(/\.\d+\z/, "")
      cue_text = lines[(ts_idx + 1)..].join(" ").gsub(/<[^>]+>/, "").squeeze(" ").strip
      next if cue_text.empty?

      speaker = nil
      if (match = cue_text.match(SPEAKER_PREFIX_REGEX))
        speaker = match[1].strip
        cue_text = match[2].strip
      end

      raw_cues << { "timestamp" => timestamp, "speaker" => speaker, "text" => cue_text }
    end

    merge_adjacent_turns(raw_cues)
  end

  def self.parse_plain_text_turns(text)
    paragraphs = text.gsub("\r\n", "\n").split(/\n{2,}/).map(&:strip).reject(&:empty?)
    paragraphs.map do |para|
      if (match = para.match(SPEAKER_PREFIX_REGEX))
        { "timestamp" => nil, "speaker" => match[1].strip, "text" => match[2].strip }
      else
        { "timestamp" => nil, "speaker" => nil, "text" => para }
      end
    end
  end

  def self.merge_adjacent_turns(cues, max_chars: 480)
    merged = []
    cues.each do |cue|
      prev = merged.last
      if prev && prev["speaker"] == cue["speaker"] && (prev["text"].length + cue["text"].length) <= max_chars
        prev["text"] = "#{prev["text"]} #{cue["text"]}"
      else
        merged << cue.dup
      end
    end
    merged
  end

  def build_payload(assets:, title:, series: nil)
    companion_index = load_companion_talks_index
    skipped_ids = []
    entries = []

    Array(assets).each do |asset|
      unless self.class.canonical_eligible?(asset)
        skipped_ids << asset.id
        next
      end

      turns = self.class.parse_turns(asset)
      next if turns.empty?

      entries << build_entry(asset, turns, companion_index)
    end

    raise ExportError, "No canonical eligible assets with transcripts found (skipped: #{skipped_ids.join(", ")})" if entries.empty?

    inferred_series = series.presence || Array(assets).first&.media_target&.series_name || "just3ws Archive"
    payload = {
      "title" => title.to_s,
      "series" => inferred_series.to_s,
      "author" => "Mike Hall (@just3ws-mike)",
      "generated_at" => Time.current.utc.strftime("%Y-%m-%d %H:%M UTC"),
      "entry_count" => entries.size,
      "entries" => entries
    }

    [payload, skipped_ids]
  end

  def render_markdown(payload)
    lines = []
    lines << "---"
    lines << "title: #{payload["title"].to_json}"
    lines << "author: #{payload["author"].to_json}"
    lines << "date: #{payload["generated_at"].to_json}"
    lines << "---"
    lines << ""
    lines << "# #{payload["title"]}"
    lines << ""
    lines << "_Series: #{payload["series"]} | Generated: #{payload["generated_at"]}_"
    lines << ""

    payload["entries"].each do |entry|
      lines << "## #{entry["title"]}"
      lines << ""
      lines << "- **Asset ID**: ##{entry["asset_id"]}"
      lines << "- **Published**: #{entry["published_at"]}" if entry["published_at"]
      lines << "- **YouTube**: #{entry["video_url"]}" if entry["video_url"]
      if (comp = entry["companion"])
        lines << "- **Companion Talk Context**: #{comp["speaker"]} (#{comp["conference"]} #{comp["year"]})"
      end
      lines << ""

      if entry["description"].present?
        lines << "### Show Notes"
        lines << ""
        lines << entry["description"]
        lines << ""
      end

      lines << "### Canonical Transcript"
      lines << ""
      entry["turns"].each do |turn|
        prefix = []
        prefix << "`[#{turn["timestamp"]}]`" if turn["timestamp"]
        prefix << "**#{turn["speaker"]}:**" if turn["speaker"]
        line = prefix.any? ? "#{prefix.join(" ")} #{turn["text"]}" : turn["text"]
        lines << line
        lines << ""
      end
    end

    "#{lines.join("\n")}\n"
  end

  def export_markdown(assets:, title:, output_path:, series: nil)
    payload, skipped_ids = build_payload(assets: assets, title: title, series: series)
    FileUtils.mkdir_p(File.dirname(output_path))
    File.write(output_path, render_markdown(payload))
    Result.new(format: "md", output_path: output_path.to_s, entry_count: payload["entry_count"], skipped_ids: skipped_ids)
  end

  def export_pdf(assets:, title:, output_path:, series: nil, typst_bin: nil)
    bin = resolve_bin(typst_bin, "TYPST_BIN", "typst")
    raise ExportError, "Typst binary not found in PATH" unless bin

    payload, skipped_ids = build_payload(assets: assets, title: title, series: series)
    FileUtils.mkdir_p(File.dirname(output_path))

    template_path = Rails.root.join(TYPST_TEMPLATE)
    raise ExportError, "Missing Typst template at #{template_path}" unless File.file?(template_path)

    # Typst restricts json() reads to files inside --root; write payload inside tmp/
    tmp_dir = Rails.root.join("tmp/exports")
    FileUtils.mkdir_p(tmp_dir)
    Tempfile.create(["monograph-", ".json"], tmp_dir) do |file|
      file.write(JSON.pretty_generate(payload))
      file.flush
      relative_json = Pathname.new(file.path).relative_path_from(Rails.root).to_s

      _stdout, stderr, status = Open3.capture3(
        bin,
        "compile",
        "--root", Rails.root.to_s,
        "--input", "data=/#{relative_json}",
        template_path.to_s,
        output_path.to_s
      )
      raise ExportError, "Typst compile failed: #{stderr.strip}" unless status.success?
    end

    Result.new(format: "pdf", output_path: output_path.to_s, entry_count: payload["entry_count"], skipped_ids: skipped_ids)
  end

  def export_epub(assets:, title:, output_path:, series: nil, pandoc_bin: nil)
    bin = resolve_bin(pandoc_bin, "PANDOC_BIN", "pandoc")
    raise ExportError, "Pandoc binary not found in PATH" unless bin

    payload, skipped_ids = build_payload(assets: assets, title: title, series: series)
    FileUtils.mkdir_p(File.dirname(output_path))

    Tempfile.create(["monograph-", ".md"]) do |file|
      file.write(render_markdown(payload))
      file.flush

      _stdout, stderr, status = Open3.capture3(
        bin,
        "-f", "markdown",
        "-t", "epub3",
        "--metadata", "title=#{payload["title"]}",
        "--metadata", "author=#{payload["author"]}",
        "-o", output_path.to_s,
        file.path
      )
      raise ExportError, "Pandoc epub export failed: #{stderr.strip}" unless status.success?
    end

    Result.new(format: "epub", output_path: output_path.to_s, entry_count: payload["entry_count"], skipped_ids: skipped_ids)
  end

  private

  def build_entry(asset, turns, companion_index)
    auto_grade = asset.sidecar_data.is_a?(Hash) ? asset.sidecar_data["auto_grade"] : nil
    grade_summary =
      if auto_grade.is_a?(Hash) && auto_grade.dig("overall", "score").present?
        {
          "overall_score" => auto_grade.dig("overall", "score"),
          "integrated_lufs" => auto_grade.dig("audio", "integrated_lufs")
        }
      end

    companion = companion_index[:by_asset][asset.id] ||
                (asset.video_id.present? ? companion_index[:by_video][asset.video_id.to_s] : nil)

    {
      "asset_id" => asset.id,
      "title" => asset.title.presence || asset.filename,
      "published_at" => asset.published_at&.utc&.strftime("%Y-%m-%d"),
      "video_url" => asset.video_id.present? ? "https://www.youtube.com/watch?v=#{asset.video_id}" : nil,
      "description" => asset.description.to_s.strip,
      "companion" => companion,
      "auto_grade" => grade_summary,
      "turns" => turns
    }
  end

  def load_companion_talks_index
    index = { by_asset: {}, by_video: {} }
    path = Rails.root.join(COMPANION_TALKS_PATH)
    return index unless File.file?(path)

    data = YAML.safe_load_file(path, aliases: false)
    Array(data["mappings"]).each do |entry|
      compact = entry.slice("speaker", "conference", "year", "confidence", "talk_title", "talk_url")
      index[:by_asset][entry["interview_asset_id"].to_i] = compact if entry["interview_asset_id"]
      index[:by_video][entry["interview_video_id"].to_s] = compact if entry["interview_video_id"].present?
    end
    index
  rescue StandardError
    index
  end

  def resolve_bin(override, env_key, binary_name)
    return override if override.present? && File.executable?(override.to_s)

    candidates = [
      ENV[env_key],
      "/opt/homebrew/bin/#{binary_name}",
      "/usr/local/bin/#{binary_name}",
      "/usr/bin/#{binary_name}"
    ].compact

    found = candidates.find { |path| File.executable?(path) }
    return found if found

    stdout, _stderr, status = Open3.capture3("which", binary_name)
    status.success? ? stdout.strip.presence : nil
  rescue StandardError
    nil
  end
end
