# frozen_string_literal: true

class TranscriptChunkerService
  TARGET_WORDS = 200
  OVERLAP_WORDS = 40

  class << self
    def chunk(media_asset)
      if media_asset.transcript_vtt.present?
        chunk_vtt(media_asset.transcript_vtt)
      elsif media_asset.transcript_text.present?
        chunk_plain_text(media_asset.transcript_text)
      else
        []
      end
    end

    def chunk_vtt(vtt_content)
      cues = parse_vtt(vtt_content)
      return [] if cues.empty?

      chunks = []
      current_words = []
      chunk_start_sec = cues.first[:start]
      chunk_end_sec = cues.first[:end]
      chunk_index = 0

      cues.each do |cue|
        cue_words = cue[:text].split(/\s+/)
        next if cue_words.empty?

        if current_words.size + cue_words.size > TARGET_WORDS && current_words.size >= 50
          # Finalize current chunk
          chunk_text = current_words.join(" ").strip
          chunks << {
            chunk_index: chunk_index,
            start_seconds: chunk_start_sec,
            end_seconds: chunk_end_sec,
            content: chunk_text
          }
          chunk_index += 1

          # Retain overlap words for semantic continuity
          overlap = current_words.last(OVERLAP_WORDS)
          current_words = overlap + cue_words
          chunk_start_sec = cue[:start]
        else
          current_words.concat(cue_words)
        end
        chunk_end_sec = cue[:end]
      end

      if current_words.any?
        chunks << {
          chunk_index: chunk_index,
          start_seconds: chunk_start_sec,
          end_seconds: chunk_end_sec,
          content: current_words.join(" ").strip
        }
      end

      chunks
    end

    def chunk_plain_text(text)
      words = text.to_s.split(/\s+/)
      return [] if words.empty?

      chunks = []
      chunk_index = 0
      i = 0

      while i < words.size
        slice = words[i...(i + TARGET_WORDS)]
        break if slice.empty?

        chunks << {
          chunk_index: chunk_index,
          start_seconds: nil,
          end_seconds: nil,
          content: slice.join(" ")
        }
        chunk_index += 1
        i += (TARGET_WORDS - OVERLAP_WORDS)
      end

      chunks
    end

    private

    def parse_vtt(vtt)
      cues = []
      lines = vtt.to_s.lines.map(&:strip)

      current_start = nil
      current_end = nil
      current_text = []

      timestamp_regex = /(\d{2}):(\d{2}):(\d{2})[.,](\d{3})\s*-->\s*(\d{2}):(\d{2}):(\d{2})[.,](\d{3})/

      lines.each do |line|
        if (m = line.match(timestamp_regex))
          new_start = parse_seconds(m[1], m[2], m[3], m[4])
          new_end = parse_seconds(m[5], m[6], m[7], m[8])

          if current_start && current_text.any?
            cues << {
              start: current_start,
              end: current_end,
              text: current_text.join(" ").gsub(/<[^>]+>/, "").strip
            }
            current_text = []
          end

          current_start = new_start
          current_end = new_end
        elsif line.empty? || line == "WEBVTT" || line.match?(/^\d+$/)
          # Skip header or cue index numbers
          next
        else
          current_text << line
        end
      end

      if current_start && current_text.any?
        cues << {
          start: current_start,
          end: current_end,
          text: current_text.join(" ").gsub(/<[^>]+>/, "").strip
        }
      end

      cues
    end

    def parse_seconds(h, m, s, ms)
      (h.to_i * 3600) + (m.to_i * 60) + s.to_i + (ms.to_f / 1000.0)
    end
  end
end
