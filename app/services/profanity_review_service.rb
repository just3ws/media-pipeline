# frozen_string_literal: true

require "cgi"
require "digest"
require "fileutils"
require "json"
require "open3"

# Transcript-led profanity flags and delivery-copy censor tones. Original media,
# transcript text, and VTT are never changed.
class ProfanityReviewService
  Cue = Data.define(:start_s, :end_s, :text, :index)
  Match = Data.define(:id, :word, :category, :start_s, :end_s, :confidence,
    :confidence_band, :timing_source, :auto_bleep, :decision, :cue_index)
  Result = Data.define(:path, :applied, :reason, :matches, :caption_vtt)
  class BleepError < StandardError; end

  TIMESTAMP = /(?<start>\d{2}:\d{2}:\d{2}[,.]\d{3})\s+-->\s+(?<end>\d{2}:\d{2}:\d{2}[,.]\d{3})/
  WORD_PATTERN = /[\p{L}\p{N}][\p{L}\p{N}'’-]*/
  REVIEW_DECISIONS = %w[bleep keep].freeze

  def self.build_review_data(vtt, confidence_json: nil)
    new(vtt).build_review_data(confidence_json: confidence_json)
  end

  def self.review_data_for(asset)
    data = asset.sidecar_data.to_h["profanity_review"]
    digest = Digest::SHA256.hexdigest(asset.transcript_vtt.to_s)
    return data if data.is_a?(Hash) && data["transcript_sha256"] == digest

    build_review_data(asset.transcript_vtt)
  end

  def self.matches_from_data(data)
    Array(data.is_a?(Hash) ? data["matches"] : nil).map do |hit|
      attrs = hit.to_h.with_indifferent_access
      Match.new(id: attrs[:id].to_s, word: attrs[:word].to_s, category: attrs[:category].to_s,
        start_s: attrs[:start_s].to_f, end_s: attrs[:end_s].to_f,
        confidence: attrs[:confidence]&.to_f, confidence_band: attrs[:confidence_band].presence || "unavailable",
        timing_source: attrs[:timing_source].presence || "vtt_estimate",
        auto_bleep: attrs[:auto_bleep] == true, decision: attrs[:decision].presence,
        cue_index: attrs[:cue_index].nil? ? nil : attrs[:cue_index].to_s.to_i)
    end
  end

  def self.apply_review_decisions!(asset, submitted)
    data = review_data_for(asset).deep_dup
    hits = Array(data["matches"])
    choices = submitted.to_h
    changed = []
    duration = asset.duration_seconds.to_f

    hits.each do |hit|
      next unless hit["category"] == "f_word"

      choice = choices[hit["id"]] || choices[hit["id"].to_sym]
      next unless choice

      attrs = choice.to_h.with_indifferent_access
      decision = attrs[:decision].to_s
      raise ArgumentError, "Choose bleep or keep for each F-word candidate" unless REVIEW_DECISIONS.include?(decision)

      start_s = Float(attrs[:start_s])
      end_s = Float(attrs[:end_s])
      raise ArgumentError, "Bleep range must be positive and no longer than four seconds" unless end_s > start_s && end_s - start_s <= 4.0
      raise ArgumentError, "Bleep range must stay within the recording" if start_s.negative? || (duration.positive? && end_s > duration)

      hit["decision"] = decision
      hit["start_s"] = start_s.round(3)
      hit["end_s"] = end_s.round(3)
      hit["timing_source"] = "operator_adjusted"
      changed << { "id" => hit["id"], "decision" => decision, "start_s" => hit["start_s"], "end_s" => hit["end_s"] }
    end

    data["reviewed_at"] = Time.current.iso8601(3)
    data["reviewed_by"] = "local_operator"
    data["matches"] = hits
    sidecar = asset.sidecar_data.to_h.deep_dup
    sidecar["profanity_review"] = data
    asset.update!(sidecar_data: sidecar)
    asset.record_event!("profanity_review_completed", details: { "matches" => changed }) if changed.any?
    data
  rescue TypeError, ArgumentError => error
    raise error if error.message.start_with?("Choose ", "Bleep range")

    raise ArgumentError, "Bleep boundaries must be numeric"
  end

  def self.unresolved_candidates(asset)
    data = review_data_for(asset)
    matches_from_data(data).select do |hit|
      hit.category == "f_word" && !hit.auto_bleep && hit.decision.blank?
    end
  end

  def self.selected_bleeps(asset)
    matches_from_data(review_data_for(asset)).select do |hit|
      hit.category == "f_word" && (hit.decision == "bleep" || (hit.auto_bleep && hit.decision != "keep"))
    end
  end

  def self.report(vtt)
    new(vtt).matches
  end

  def initialize(vtt, review_data: nil)
    @vtt = vtt.to_s
    @config = PipelineConfigService.profanity_filter
    @review_data = review_data
  end

  def build_review_data(confidence_json: nil)
    return { "version" => 1, "transcript_sha256" => Digest::SHA256.hexdigest(@vtt), "matches" => [] } unless @config.fetch("scan_enabled", true)

    token_hits = confidence_json.present? ? token_confidence_hits(confidence_json) : []
    cue_hits = cues.flat_map { |cue| matches_for_cue(cue) }
    hits = token_hits + cue_hits.reject do |cue_hit|
      token_hits.any? { |token_hit| normalize(token_hit["word"]) == normalize(cue_hit["word"]) && token_hit["cue_index"] == cue_hit["cue_index"] }
    end
    threshold = @config.fetch("automatic_confidence_minimum", 0.92).to_f
    hits.each_with_index do |hit, index|
      hit["id"] = "p#{index + 1}"
      hit["auto_bleep"] = hit["category"] == "f_word" && hit["confidence"].to_f >= threshold
      hit["decision"] = hit["auto_bleep"] ? "bleep" : nil
    end
    {
      "version" => 1,
      "transcript_sha256" => Digest::SHA256.hexdigest(@vtt),
      "confidence_source" => token_hits.any? ? "whisper_json_full" : "unavailable",
      "automatic_confidence_minimum" => threshold,
      "matches" => hits
    }
  end

  def matches
    data = @review_data || build_review_data
    self.class.matches_from_data(data)
  end

  def caption_vtt
    replacements = matches.select do |hit|
      hit.category == "f_word" && (hit.decision == "bleep" || (hit.auto_bleep && hit.decision != "keep"))
    end
    return @vtt if replacements.empty?

    lines = @vtt.lines
    cue_ranges.each do |cue_index, range|
      replacements.select { |hit| hit.cue_index == cue_index }.each do |hit|
        siblings = matches.select do |candidate|
          candidate.cue_index == cue_index && candidate.category == "f_word" && normalize(candidate.word) == normalize(hit.word)
        end.sort_by(&:start_s)
        occurrence = siblings.index { |candidate| candidate.id == hit.id }.to_i
        escaped = Regexp.escape(hit.word)
        seen = 0
        range.each do |line_index|
          lines[line_index] = lines[line_index].gsub(/(?<![\p{L}\p{N}])#{escaped}(?![\p{L}\p{N}])/i) do |word|
            replace = seen == occurrence
            seen += 1
            replace ? "[bleep]" : word
          end
        end
      end
    end
    lines.join
  end

  def prepare_upload_copy(asset:, working_file:, audio_bypassed: false, ffmpeg_bin: nil)
    candidates = matches.select { |hit| hit.category == "f_word" && (hit.decision == "bleep" || (hit.auto_bleep && hit.decision != "keep")) }
    return result(working_file, false, "disabled", []) unless @config.fetch("scan_enabled", true) && @config.fetch("auto_bleep", true)
    return result(working_file, false, "audio_bypassed", []) if audio_bypassed
    return result(working_file, false, "no_automatic_terms", []) if candidates.empty?

    binary = ffmpeg_bin.presence || PipelineConfigService.ffmpeg_bin
    raise BleepError, "Automatic profanity bleep required but FFmpeg is unavailable" if binary.blank?
    raise BleepError, "Automatic profanity bleep required but media source is unavailable" unless working_file.present? && File.file?(working_file)

    output = derived_path(working_file)
    FileUtils.rm_f(output)
    intervals = candidates.map { |hit| "between(t,#{format("%.3f", hit.start_s)},#{format("%.3f", hit.end_s)})" }.join("+")
    frequency = @config.fetch("beep_frequency_hz", 880).to_i.clamp(300, 3000)
    gain = @config.fetch("beep_gain", 0.65).to_f.clamp(0.05, 0.8)
    tone_volume = "#{gain}*min(1,#{intervals})"
    graph = "[0:a:0]volume=0:enable='#{intervals}'[program];" \
      "[1:a:0]volume='#{tone_volume}':eval=frame[tone];" \
      "[program][tone]amix=inputs=2:duration=first:normalize=0[aout]"
    command = [binary, "-hide_banner", "-loglevel", "error", "-y", "-i", working_file,
      "-f", "lavfi", "-i", "sine=frequency=#{frequency}:sample_rate=48000",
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

  def token_confidence_hits(json_source)
    parsed = json_source.is_a?(Hash) ? json_source : JSON.parse(json_source.to_s)
    Array(parsed["transcription"]).each_with_index.flat_map do |segment, segment_index|
      tokens = Array(segment["tokens"])
      spans = []
      cursor = 0
      joined = tokens.map do |token|
        text = token["text"].to_s
        spans << { from: cursor, to: cursor + text.length, token: token }
        cursor += text.length
        text
      end.join
      joined.to_enum(:scan, WORD_PATTERN).filter_map do
        word_match = Regexp.last_match
        word = word_match[0]
        category = category_for(word)
        next unless category

        overlapping = spans.select { |span| span[:from] < word_match.end(0) && span[:to] > word_match.begin(0) }.map { |span| span[:token] }
        confidence_values = overlapping.filter_map { |token| Float(token["p"], exception: false) }.select { |value| value.between?(0, 1) }
        start_s = overlapping.filter_map { |token| token_seconds(token, "from") }.min
        end_s = overlapping.filter_map { |token| token_seconds(token, "to") }.max
        unless start_s && end_s && end_s > start_s
          fallback = fallback_time_for(word, segment_index)
          start_s, end_s = fallback
        end
        next unless start_s && end_s && end_s > start_s

        confidence = confidence_values.min
        {
          "word" => word, "category" => category, "start_s" => start_s.round(3), "end_s" => end_s.round(3),
          "confidence" => confidence&.round(4), "confidence_band" => confidence_band(confidence),
          "timing_source" => "whisper_token_timestamps", "cue_index" => cue_index_for(start_s, word)
        }
      end
    end
  rescue JSON::ParserError, TypeError
    []
  end

  def fallback_time_for(word, segment_index)
    cue = cues.find { |item| item.index == segment_index } || cues.find { |item| item.text.match?(/(?<![\p{L}\p{N}])#{Regexp.escape(word)}(?![\p{L}\p{N}])/i) }
    return unless cue

    match = cue.text.match(/(?<![\p{L}\p{N}])#{Regexp.escape(word)}(?![\p{L}\p{N}])/i)
    return [cue.start_s, cue.end_s] unless match

    left = cue.text[0...match.begin(0)].to_s.length
    width = match[0].length
    [cue.start_s + (cue.end_s - cue.start_s) * left / [cue.text.length, 1].max,
      cue.start_s + (cue.end_s - cue.start_s) * (left + width) / [cue.text.length, 1].max]
  end

  def token_seconds(token, edge)
    offset = token["offsets"].to_h[edge]
    return offset.to_s.to_f / 1000.0 if offset.to_s.to_f.positive?

    timestamp = token["timestamps"].to_h[edge].to_s.tr(",", ".")
    return if timestamp.blank? || timestamp.match?(/\A00:00:00\.000\z/)

    hours, minutes, seconds = timestamp.split(":")
    hours.to_i * 3600 + minutes.to_i * 60 + seconds.to_f
  end

  def matches_for_cue(cue)
    cue.text.to_enum(:scan, WORD_PATTERN).filter_map do
      word_match = Regexp.last_match
      word = word_match[0]
      category = category_for(word)
      next unless category

      left = cue.text[0...word_match.begin(0)].to_s.length
      width = word.length
      cue_length = [cue.text.length, 1].max
      duration = cue.end_s - cue.start_s
      from = cue.start_s + duration * left / cue_length
      to = cue.start_s + duration * (left + width) / cue_length
      {
        "word" => word, "category" => category, "start_s" => from.round(3), "end_s" => to.round(3),
        "confidence" => nil, "confidence_band" => "unavailable", "timing_source" => "estimated_within_vtt_cue",
        "cue_index" => cue.index
      }
    end
  end

  def category_for(word)
    normalized = normalize(word)
    return "f_word" if normalized_terms("auto_bleep_terms").include?(normalized)
    return "profanity" if normalized_terms("review_terms").include?(normalized)

    nil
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
        text = CGI.unescapeHTML(lines[(index + 1)...finish].join(" ").gsub(/<[^>]*>/, " ")).gsub(/\s+/, " ").strip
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

  def cue_index_for(time_s, word)
    cue = cues.find { |item| item.start_s <= time_s && item.end_s >= time_s }
    cue ||= cues.select { |item| item.text.match?(/(?<![\p{L}\p{N}])#{Regexp.escape(word)}(?![\p{L}\p{N}])/i) }
      .min_by { |item| (item.start_s - time_s).abs }
    cue&.index
  end

  def confidence_band(confidence)
    return "unavailable" if confidence.nil?
    return "high" if confidence >= 0.92
    return "medium" if confidence >= 0.70

    "low"
  end

  def normalized_terms(key)
    Array(@config[key]).map { |term| normalize(term) }
  end

  def normalize(value)
    value.to_s.downcase.tr("’", "'").gsub(/[^\p{L}\p{N}']/u, "")
  end

  def seconds(timestamp)
    hours, minutes, rest = timestamp.tr(",", ".").split(":")
    hours.to_i * 3600 + minutes.to_i * 60 + rest.to_f
  end

  def derived_path(source)
    ext = File.extname(source).presence || ".mp4"
    File.join(File.dirname(source), "#{File.basename(source, ext)}.profanity-bleeped#{ext}")
  end
end
