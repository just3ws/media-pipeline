# frozen_string_literal: true

# CadenceAnalyzerService evaluates Whisper transcripts and media assets to compute
# speech cadence metrics (speaking tempo WPM, word count, turn density), sentiment polarity,
# and thematic vocabulary focus (ported and enhanced from bin/analyze_ramblin_cadence.rb).
class CadenceAnalyzerService
  DEFAULT_CONVERSATIONAL_WPM = 142.0

  POSITIVE_TERMS = %w[
    good great excited fascinating cool helpful progress clear crisp clean
    fantastic enjoy fun cute love hope build curious solved appreciate
  ].freeze

  CONTEMPLATIVE_TERMS = %w[
    wonder reflection think speculate explore consider puzzle question
    interesting paradox balance nuance perspective observation premise alien
  ].freeze

  FRICTION_TERMS = %w[
    incident problem bug crash stuck fail difficult complicated lost
    fatigue exhausted slow broken struggle friction tension noise mess
  ].freeze

  TECHNICAL_DOMAINS = {
    "craftsmanship" => %w[craft legacy refactor solid testing katas clean design architecture scmc],
    "systems" => %w[distributed queue tracing otel metrics latency concurrency kafka streaming dsp dehum],
    "ai_cognition" => %w[whisper llm intelligence consciousness model alien symbol chinese blindsight vector],
    "autobiographical" => %w[midwest farmer train metra station father mom family childhood ogilvie]
  }.freeze

  class << self
    def analyze_asset(asset)
      return nil unless asset&.transcript_text.present?

      text = asset.transcript_text.to_s
      words = text.downcase.scan(/[a-z0-9'-]+/)
      word_count = words.size
      return nil if word_count.zero?

      sentences = text.split(/(?<=[.?!])\s+/).reject(&:blank?)
      turn_count = [(sentences.size / 4.0).ceil, 1].max

      duration_sec = if asset.duration_seconds.to_f.positive?
                       asset.duration_seconds.to_f
      else
                       (word_count.to_f / DEFAULT_CONVERSATIONAL_WPM) * 60.0
      end

      wpm = duration_sec.positive? ? ((word_count.to_f / duration_sec) * 60.0).round(1) : DEFAULT_CONVERSATIONAL_WPM
      sentiment = compute_sentiment(words)
      themes = compute_themes(words)
      top_domain, top_count = themes.max_by { |_k, v| v }

      {
        word_count: word_count,
        turn_count: turn_count,
        words_per_turn: (word_count.to_f / turn_count).round(1),
        duration_seconds: duration_sec.round(1),
        wpm: wpm,
        sentiment: sentiment,
        thematic_focus: themes,
        top_domain: top_count.to_i.positive? ? top_domain : "general_reflection"
      }
    end

    def cohort_summary(scope = MediaAsset.where.not(transcript_text: [nil, ""]))
      profiles = scope.filter_map { |asset| analyze_asset(asset) }
      return { total_assets: 0, total_words: 0, average_wpm: 0.0, tones: {}, domains: {} } if profiles.empty?

      avg_wpm = (profiles.sum { |p| p[:wpm] } / profiles.size.to_f).round(1)
      tones = profiles.group_by { |p| p.dig(:sentiment, :tone) }.transform_values(&:count)
      domains = profiles.group_by { |p| p[:top_domain] }.transform_values(&:count)

      {
        total_assets: profiles.size,
        total_words: profiles.sum { |p| p[:word_count] },
        average_wpm: avg_wpm,
        tones: tones,
        domains: domains
      }
    end

    def compute_sentiment(words)
      pos_count = words.count { |w| POSITIVE_TERMS.include?(w) }
      contemplative_count = words.count { |w| CONTEMPLATIVE_TERMS.include?(w) }
      friction_count = words.count { |w| FRICTION_TERMS.include?(w) }

      total_matched = pos_count + contemplative_count + friction_count
      polarity = total_matched.zero? ? 0.0 : ((pos_count - friction_count).to_f / total_matched).round(2)

      tone = if polarity > 0.25
               "optimistic_constructive"
      elsif polarity < -0.25
               "friction_investigative"
      elsif contemplative_count >= pos_count && contemplative_count >= friction_count && contemplative_count.positive?
               "reflective_contemplative"
      else
               "balanced_pragmatic"
      end

      {
        polarity: polarity,
        tone: tone,
        counts: {
          positive: pos_count,
          contemplative: contemplative_count,
          friction: friction_count
        }
      }
    end

    def compute_themes(words)
      TECHNICAL_DOMAINS.transform_values do |keywords|
        words.count { |w| keywords.include?(w) }
      end
    end
  end
end
