# frozen_string_literal: true

require "cgi"
require "fileutils"
require "open3"

# Transcript-led profanity flags and delivery-copy censor tones. Original media,
# transcript text, and VTT are never changed.
class ProfanityReviewService
  Cue = Data.define(:start_s, :end_s, :text, :index)
  Match = Data.define(:word, :category, :start_s, :end_s, :cue_index, :auto_bleep)
  Result = Data.define(:path, :applied, :reason, :matches, :caption_vtt)
  class BleepError < StandardError; end

  TIMESTAMP = /(?<start>\d{2}:\d{2}:\d{2}\.\d{3})\s+-->\s+(?<end>\d{2}:\d{2}:\d{2}\.\d{3})/

  def self.report(vtt)
    new(vtt).matches
  end

  def initialize(vtt)
    @vtt = vtt.to_s
    @config = PipelineConfigService.profanity_filter
  end

  def matches
    return [] unless @config.fetch("scan_enabled", true)

    @matches ||= cues.flat_map { |cue| matches_for(cue) }.sort_by(&:start_s)
  end

  def caption_vtt
    replacements = matches.select(&:auto_bleep).group_by(&:cue_index)
    return @vtt if replacements.empty?

    lines = @vtt.lines
    cue_ranges.each do |cue_index, range|
      words = replacements[cue_index]
      next unless words

      words.each do |match|
        escaped = Regexp.escape(match.word)
        range.each do |line_index|
          lines[line_index] = lines[line_index].gsub(/(?<![\p{L}\p{N}])#{escaped}(?![\p{L}\p{N}])/i, "[bleep]")
        end
      end
    end
    lines.join
  end

  def prepare_upload_copy(asset:, working_file:, audio_bypassed: false, ffmpeg_bin: nil)
    candidates = matches.select(&:auto_bleep)
    return result(working_file, false, "disabled", []) unless @config.fetch("scan_enabled", true) && @config.fetch("auto_bleep", true)
    return result(working_file, false, "audio_bypassed", []) if audio_bypassed
    return result(working_file, false, "no_automatic_terms", []) if candidates.empty?

    binary = ffmpeg_bin.presence || PipelineConfigService.ffmpeg_bin
    raise BleepError, "Automatic profanity bleep required but FFmpeg is unavailable" if binary.blank?
    raise BleepError, "Automatic profanity bleep required but media source is unavailable" unless working_file.present? && File.file?(working_file)

    output = derived_path(working_file)
    FileUtils.rm_f(output)
    intervals = candidates.map { |match| "between(t,#{format("%.3f", match.start_s)},#{format("%.3f", match.end_s)})" }.join("+")
    frequency = @config.fetch("beep_frequency_hz", 880).to_i.clamp(300, 3000)
    gain = @config.fetch("beep_gain", 0.22).to_f.clamp(0.05, 0.8)
    graph = "[0:a:0]volume=0:enable='#{intervals}'[program];" \
      "[1:a:0]volume=#{gain}:enable='#{intervals}'[tone];" \
      "[program][tone]amix=inputs=2:duration=first:normalize=0[aout]"
    command = [binary, "-hide_banner", "-loglevel", "error", "-y", "-i", working_file,
      "-f", "lavfi", "-i", "sine=frequency=#{frequency}:sample_rate=48000:amplitude=0.8",
      "-filter_complex", graph, "-map", "0:v?", "-map", "[aout]", "-c:v", "copy",
      "-c:a", "aac", "-b:a", "192k", "-shortest", "-movflags", "+faststart", output]
    _stdout, stderr, status = Open3.capture3(*command)
    unless status.success? && File.file?(output) && File.size(output).positive?
      FileUtils.rm_f(output)
      raise BleepError, "Automatic profanity bleep failed for asset ##{asset.id}: #{stderr.to_s.lines.first.to_s.strip[0, 180]}"
    end

    Result.new(path: output, applied: true, reason: "automatic_f_word_bleep", matches: candidates, caption_vtt: caption_vtt)
  end

  private

  def result(path, applied, reason, hits)
    Result.new(path: path, applied: applied, reason: reason, matches: hits, caption_vtt: @vtt)
  end

  def matches_for(cue)
    words = cue.text.to_enum(:scan, /[\p{L}\p{N}][\p{L}\p{N}'’-]*/).map { Regexp.last_match }
    f_terms = normalized_terms("auto_bleep_terms")
    review_terms = normalized_terms("review_terms")
    words.filter_map do |word_match|
      word = normalize(word_match[0])
      auto_bleep = f_terms.include?(word)
      next unless auto_bleep || review_terms.include?(word)

      left = cue.text[0...word_match.begin(0)].to_s.length
      width = word_match[0].length
      cue_length = [cue.text.length, 1].max
      duration = cue.end_s - cue.start_s
      from = cue.start_s + duration * left / cue_length
      to = cue.start_s + duration * (left + width) / cue_length
      padding = auto_bleep ? 0.04 : 0.0
      Match.new(word: word_match[0], category: auto_bleep ? "f_word" : "profanity",
        start_s: [from - padding, cue.start_s].max, end_s: [to + padding, cue.end_s].min,
        cue_index: cue.index, auto_bleep: auto_bleep)
    end
  end

  def cues
    @cues ||= begin
      lines = @vtt.lines
      ranges = []
      out = []
      lines.each_with_index do |line, index|
        stamp = line.match(TIMESTAMP)
        next unless stamp

        finish = (index + 1...lines.length).find { |i| lines[i].strip.empty? } || lines.length
        text = lines[(index + 1)...finish].join(" ").gsub(/<[^>]*>/, " ")
        text = CGI.unescapeHTML(text).gsub(/\s+/, " ").strip
        cue_index = out.length
        out << Cue.new(start_s: seconds(stamp[:start]), end_s: seconds(stamp[:end]), text: text, index: cue_index)
        ranges << [cue_index, (index + 1)...finish]
      end
      @cue_ranges = ranges
      out
    end
  end

  def cue_ranges
    cues
    @cue_ranges.to_h
  end

  def normalized_terms(key)
    Array(@config[key]).map { |term| normalize(term) }
  end

  def normalize(value)
    value.to_s.downcase.tr("’", "'").gsub(/[^\p{L}\p{N}']/u, "")
  end

  def seconds(timestamp)
    hours, minutes, rest = timestamp.split(":")
    hours.to_i * 3600 + minutes.to_i * 60 + rest.to_f
  end

  def derived_path(source)
    ext = File.extname(source).presence || ".mp4"
    File.join(File.dirname(source), "#{File.basename(source, ext)}.profanity-bleeped#{ext}")
  end
end
