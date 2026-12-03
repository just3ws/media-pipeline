# frozen_string_literal: true

require "json"
require "set"

module Ztranscribe
  class DoubtDetector
    LOW_CONF  = 0.50
    DICT_PATH = "/usr/share/dict/words"

    COMMON = %w[
      the a an and but or so if then when while i i'm you we they he she it this
      that these those there here what why how now okay ok yeah right well let
      let's because just really actually basically like to of in on for with as
      at by from is are was my your our their one two first second next also
    ].to_set

    Doubt = Struct.new(:heard, :signal, :min_prob, :first_off, :count, :in_dict, :context, keyword_init: true) do
      def timestamp
        return "??:??" unless first_off

        s = first_off / 1000
        format("%02d:%02d", s / 60, s % 60)
      end

      def anchor
        "seg-#{first_off || 0}"
      end
    end

    def self.dictionary
      @dictionary ||= File.exist?(DICT_PATH) ? File.readlines(DICT_PATH, chomp: true).map(&:downcase).to_set : Set.new
    end

    def initialize(json_path, known_forms, diarization_path = nil, speaker_map = {})
      @data = JSON.parse(File.read(json_path))
      @known = known_forms
      @dict = self.class.dictionary
      @speaker_map = speaker_map || {}
      @diarization = if diarization_path && File.file?(diarization_path)
                       JSON.parse(File.read(diarization_path))
      end
    end

    def doubts
      found = {}
      Array(@data["transcription"]).each do |seg|
        prev_end = true
        words_from_tokens(Array(seg["tokens"])).each do |w|
          raw = w[:word]
          clean = raw.gsub(/\A[^\w']+|[^\w']+\z/, "")
          if clean.empty?
            prev_end = !(raw =~ /[.!?]\z/).nil?
            next
          end

          cf = clean.downcase
          base = cf.sub(/'s\z/, "")
          sentence_initial = prev_end
          prev_end = !(raw =~ /[.!?]\z/).nil?
          next if @known.include?(cf) || @known.include?(base) || COMMON.include?(cf)

          acronym = clean.length >= 2 && clean == clean.upcase && clean.match?(/[A-Z]/)
          titlecase = clean[0].match?(/[A-Z]/) && clean != clean.upcase
          proper = acronym || (titlecase && !sentence_initial)
          novel = proper || !@dict.include?(cf)

          signal = if w[:prob] < LOW_CONF && novel
                     "LOW_CONFIDENCE"
          elsif proper
                     "UNKNOWN_ENTITY"
          end
          next unless signal

          d = found[cf] ||= Doubt.new(
            heard: clean,
            signal: signal,
            min_prob: w[:prob],
            first_off: w[:off],
            count: 0,
            in_dict: @dict.include?(cf),
            context: seg["text"].to_s.strip
          )
          d.count += 1
          d.min_prob = [d.min_prob, w[:prob]].min
          d.signal = "LOW_CONFIDENCE" if signal == "LOW_CONFIDENCE"
        end
      end
      found.values.sort_by { |d| [d.signal == "LOW_CONFIDENCE" ? 0 : 1, d.in_dict ? 1 : 0, d.min_prob] }
    end

    def segments
      Array(@data["transcription"]).filter_map do |seg|
        text = seg["text"].to_s.strip
        next if text.empty?

        off = seg.dig("offsets", "from").to_i
        s_time = off / 1000.0
        s = s_time.to_i

        speaker = "UNKNOWN"
        if @diarization && @diarization["turns"]
          end_time = seg.dig("offsets", "to").to_i / 1000.0
          speakers = Hash.new(0)
          @diarization["turns"].each do |t|
            overlap = [0, [end_time, t["end"]].min - [s_time, t["start"]].max].max
            speakers[t["speaker"]] += overlap if overlap > 0
          end
          speaker = speakers.max_by { |_, v| v }&.first || "UNKNOWN"
        end

        { off: off, ts: format("%02d:%02d", s / 60, s % 60), text: text, speaker: speaker, speaker_name: @speaker_map[speaker] }
      end
    end

    private

    def words_from_tokens(tokens)
      out = []
      buf = +""
      probs = []
      off = nil
      flush = lambda do
        w = buf.strip
        out << { word: w, prob: (probs.min || 1.0), off: off } unless w.empty?
        buf = +""
        probs = []
        off = nil
      end
      tokens.each do |tok|
        txt = tok["text"].to_s
        next if txt.start_with?("[")

        flush.call if txt.start_with?(" ") && !buf.empty?
        off ||= tok.dig("offsets", "from")
        buf << txt
        probs << (tok["p"] || 1.0).to_f
      end
      flush.call
      out
    end
  end
end
