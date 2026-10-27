# frozen_string_literal: true

# SentimentInsightClassifierService implements a two-pronged local cognitive analyzer:
#
# Prong 1 (Affective Tone Classifier):
# Evaluates speaker emotional state, cognitive friction, annoyance, and anger to
# detect when the speaker was upset, frustrated, or tense. Triggers mindfulness alerts
# with concrete reasons, excerpts, and timestamps.
#
# Prong 2 (Pinnable Insight Extractor):
# Extracts high-value heuristics, epiphanies, mental models, and principles.
# Formats ready-to-pin YouTube comments with timestamps, discussion questions,
# and social hooks for LinkedIn and Mastodon.
#
# ponytail: local lexicon and pattern matcher with VTT cue interpolation: fast, zero-egress,
# deterministic for single-operator studio; upgrade trigger: local Ollama/Mistral integration
# on port 11500 if nuanced multi-party irony detection is required.
class SentimentInsightClassifierService
  DEFAULT_CONVERSATIONAL_WPM = 142.0

  # --- PRONG 1: AFFECTIVE TONE LEXICONS ---

  SHARP_ANGER_TERMS = %w[
    angry pissed pissed-off annoyed annoying frustrating frustrated
    furious fury rage mad hate hated disgusting bullshit crap garbage
    shit damn hell ridiculous nonsense stupid idiot dumb suck sucks
    sucked disaster screw screwed ruined fed-up sick-of nightmare
  ].freeze

  FRICTION_STRUGGLE_TERMS = %w[
    stuck exhausted fatigue fatigued painful struggling struggle fight
    fighting failing fail failure broken mess chaos grind burnout desperate
    giving-up trapped impossible hopeless headache stall stalled friction
    tension defensive friction-heavy friction-ridden noise waste
  ].freeze

  SHARP_ANGER_PATTERNS = [
    /sick and tired/i,
    /waste of (my|our)?\s*time/i,
    /pain in the (ass|neck)/i,
    /drives? me crazy/i,
    /drives? me nuts/i,
    /fed up with/i,
    /can't stand/i,
    /what the hell/i,
    /makes no sense/i,
    /complete garbage/i,
    /total mess/i,
    /so frustrating/i,
    /so pissed/i,
    /really irritated/i,
    /absolutely ridiculous/i
  ].freeze

  REFLECTIVE_TERMS = %w[
    observe observing observation notice noticing ponder speculate wonder
    curiosity curious consider considering contemplative perspective balance
    nuance gentle calm patience listening stillness context grounding
    introspective inquiry paradox thoughtful humility humble
  ].freeze

  OPTIMISM_TERMS = %w[
    excited thrilling fantastic delightful wonderful elegant crisp clean
    momentum progress joyful flow harmony build building solve solved
    triumph gratitude grateful confident energetic productive proud promising
  ].freeze

  # --- PRONG 2: PINNABLE INSIGHT LEXICONS ---

  INSIGHT_TERMS = %w[
    realized realization epiphany breakthrough aha eureka unlocked fundamental
    heuristic heuristics mental-model paradigm distinctions distinction invariance
    invariant essence foundational underlying premise thesis synthesis axiom
    rule-of-thumb second-order core-lesson crystallize crystallized principle
    principles trade-off trade-offs cohesion coupling decoupling provenance
    emergence emergent boundaries discipline mastery craftsmanship
  ].freeze

  INSIGHT_PATTERNS = [
    /the (core|key|fundamental|underlying|main) (lesson|insight|heuristic|principle|distinction|truth) is/i,
    /what (really|truly|actually) matters is/i,
    /it (suddenly|finally|really) clicked/i,
    /the mental model here is/i,
    /rule of thumb:?/i,
    /the trade-off (between|of)/i,
    /the essence of .* is/i,
    /I realized (that)?/i,
    /the lesson learned is/i,
    /first principles/i,
    /not because .*, but because/i,
    /the difference between .* and .* is/i
  ].freeze

  class << self
    def analyze_asset(asset)
      return empty_result unless asset&.transcript_text.present?

      analyze(
        asset.transcript_text,
        vtt: asset.transcript_vtt,
        asset: asset,
        duration_seconds: asset.duration_seconds
      )
    end

    def analyze(text, vtt: nil, asset: nil, duration_seconds: nil, wpm: nil)
      new(text, vtt: vtt, asset: asset, duration_seconds: duration_seconds, wpm: wpm).analyze
    end

    def empty_result
      {
        primary_tone: "neutral_pragmatic",
        confidence: 0.0,
        scores: {
          frustration: 0.0,
          insight: 0.0,
          reflective: 0.0,
          optimism: 0.0
        },
        mindfulness_flag: false,
        mindfulness_reasons: [],
        friction_excerpts: [],
        pinnable_candidate: false,
        insights: [],
        suggested_pinned_comment: nil,
        social_hooks: []
      }
    end
  end

  def initialize(text, vtt: nil, asset: nil, duration_seconds: nil, wpm: nil)
    @raw_text = text.to_s
    @vtt = vtt.presence || asset&.transcript_vtt
    @asset = asset
    @duration_sec = duration_seconds.to_f.positive? ? duration_seconds.to_f : asset&.duration_seconds.to_f
    @wpm = wpm.to_f.positive? ? wpm.to_f : nil
  end

  def analyze
    return self.class.empty_result if @raw_text.blank?

    words = @raw_text.downcase.scan(/[a-z0-9'-]+/)
    word_count = words.size
    return self.class.empty_result if word_count.zero?

    compute_effective_wpm(word_count)
    cues = parse_vtt_cues(@vtt)
    sentences = extract_sentences(@raw_text, cues)

    # Prong 1: Affective Tone Analysis
    affective_result = evaluate_affective_tone(words, sentences, word_count)

    # Prong 2: Pinnable Insight Extraction
    insight_result = evaluate_pinnable_insights(sentences, words, word_count)

    {
      primary_tone: affective_result[:primary_tone],
      confidence: affective_result[:confidence],
      scores: {
        frustration: affective_result[:frustration_score],
        insight: insight_result[:insight_score],
        reflective: affective_result[:reflective_score],
        optimism: affective_result[:optimism_score]
      },
      mindfulness_flag: affective_result[:mindfulness_flag],
      mindfulness_reasons: affective_result[:mindfulness_reasons],
      friction_excerpts: affective_result[:friction_excerpts],
      pinnable_candidate: insight_result[:pinnable_candidate],
      insights: insight_result[:insights],
      suggested_pinned_comment: insight_result[:suggested_pinned_comment],
      social_hooks: insight_result[:social_hooks]
    }
  end

  private

  def compute_effective_wpm(word_count)
    return if @wpm.present?

    @wpm = if @duration_sec.positive?
             ((word_count.to_f / @duration_sec) * 60.0).round(1)
    else
             DEFAULT_CONVERSATIONAL_WPM
    end
  end

  # --- PRONG 1 EVALUATION ---

  def evaluate_affective_tone(words, sentences, word_count)
    sharp_hits = words.count { |w| SHARP_ANGER_TERMS.include?(w) }
    friction_hits = words.count { |w| FRICTION_STRUGGLE_TERMS.include?(w) }
    reflective_hits = words.count { |w| REFLECTIVE_TERMS.include?(w) }
    optimism_hits = words.count { |w| OPTIMISM_TERMS.include?(w) }

    pattern_anger_hits = SHARP_ANGER_PATTERNS.count { |pat| @raw_text.match?(pat) }

    # Rate per 100 words
    effective_words = [word_count, 30].max.to_f
    frustration_rate = ((sharp_hits * 1.5 + friction_hits + pattern_anger_hits * 2.0) / effective_words) * 100.0
    reflective_rate = (reflective_hits / effective_words) * 100.0
    optimism_rate = (optimism_hits / effective_words) * 100.0

    # Cadence pacing modulation: rapid speech (> 160 WPM) amplifies agitation
    pacing_boost = (@wpm > 160.0 && (sharp_hits + pattern_anger_hits).positive?) ? 1.25 : 1.0

    frustration_score = [(frustration_rate / 3.0) * pacing_boost, 1.0].min.round(2)
    reflective_score = [(reflective_rate / 2.5), 1.0].min.round(2)
    optimism_score = [(optimism_rate / 2.5), 1.0].min.round(2)

    # Detect friction excerpts from sentences
    friction_excerpts = extract_friction_excerpts(sentences)

    # Mindfulness Flagging
    mindfulness_flag = false
    mindfulness_reasons = []

    detected_sharp = words.select { |w| SHARP_ANGER_TERMS.include?(w) }.uniq.take(5)
    detected_patterns = SHARP_ANGER_PATTERNS.select { |pat| @raw_text.match?(pat) }.map(&:source).take(3)

    if frustration_score >= 0.35
      mindfulness_flag = true
      mindfulness_reasons << "High emotional friction density (score: #{frustration_score})"
    end

    if detected_sharp.any? || detected_patterns.any?
      mindfulness_flag = true
      markers = (detected_sharp + detected_patterns).join(", ")
      mindfulness_reasons << "Detected explicit anger or irritation markers: #{markers}"
    end

    if frustration_score >= 0.20 && @wpm > 165.0
      mindfulness_flag = true
      mindfulness_reasons << "Elevated delivery tempo (#{@wpm} WPM) combined with cognitive friction"
    end

    # Determine primary tone
    primary_tone, confidence = decide_primary_tone(frustration_score, reflective_score, optimism_score)

    {
      primary_tone: primary_tone,
      confidence: confidence,
      frustration_score: frustration_score,
      reflective_score: reflective_score,
      optimism_score: optimism_score,
      mindfulness_flag: mindfulness_flag,
      mindfulness_reasons: mindfulness_reasons,
      friction_excerpts: friction_excerpts
    }
  end

  def decide_primary_tone(frustration, reflective, optimism)
    tones = [
      ["frustrated_agitated", frustration],
      ["reflective_grounded", reflective],
      ["constructive_optimistic", optimism]
    ]

    highest_tone, highest_score = tones.max_by { |_t, s| s }

    if highest_score < 0.20
      ["neutral_pragmatic", 0.50]
    else
      [highest_tone, [highest_score + 0.15, 0.95].min.round(2)]
    end
  end

  def extract_friction_excerpts(sentences)
    scored_sentences = sentences.filter_map do |s|
      words = s[:text].downcase.scan(/[a-z0-9'-]+/)
      hit_count = (words & (SHARP_ANGER_TERMS + FRICTION_STRUGGLE_TERMS)).size +
                  SHARP_ANGER_PATTERNS.count { |pat| s[:text].match?(pat) } * 2

      next unless hit_count.positive?

      score = [hit_count.to_f / [words.size, 5].max, 1.0].min.round(2)
      {
        text: clean_sentence(s[:text]),
        timestamp: s[:timestamp],
        score: score
      }
    end

    scored_sentences.sort_by { |s| -s[:score] }.take(3)
  end

  # --- PRONG 2 EVALUATION ---

  def evaluate_pinnable_insights(sentences, words, word_count)
    insight_hits = words.count { |w| INSIGHT_TERMS.include?(w) }
    pattern_hits = INSIGHT_PATTERNS.count { |pat| @raw_text.match?(pat) }

    effective_words = [word_count, 30].max.to_f
    insight_rate = ((insight_hits + pattern_hits * 2.5) / effective_words) * 100.0
    insight_score = [(insight_rate / 2.5), 1.0].min.round(2)

    candidate_insights = extract_candidate_insights(sentences)
    pinnable_candidate = (insight_score >= 0.30 || candidate_insights.any? { |c| c[:score] >= 0.70 }) && candidate_insights.any?

    suggested_comment = generate_pinned_comment(candidate_insights)
    social_hooks = generate_social_hooks(candidate_insights)

    {
      insight_score: insight_score,
      pinnable_candidate: pinnable_candidate,
      insights: candidate_insights,
      suggested_pinned_comment: suggested_comment,
      social_hooks: social_hooks
    }
  end

  def extract_candidate_insights(sentences)
    candidates = sentences.filter_map do |s|
      text = s[:text].strip
      words = text.downcase.scan(/[a-z0-9'-]+/)
      wc = words.size
      next if wc < 7 || wc > 45 # filter out trivial fragments and overly long run-ons

      score = 0.0
      category = "heuristic"

      # Lexicon matches
      term_matches = words.count { |w| INSIGHT_TERMS.include?(w) }
      score += term_matches * 0.25

      # Pattern matches
      INSIGHT_PATTERNS.each do |pat|
        if text.match?(pat)
          score += 0.50
          category = "epiphany"
        end
      end

      # Structural indicators
      score += 0.20 if text =~ /\b(not because|instead of|rather than|the difference between)\b/i
      score += 0.15 if text =~ /\b(always|never|key|essential|fundamental|rule)\b/i
      score -= 0.25 if text =~ /\A(um|uh|so yeah|like|you know)\b/i

      next if score < 0.40

      {
        text: clean_sentence(text),
        timestamp: s[:timestamp] || "00:00",
        score: [score, 1.0].min.round(2),
        category: category
      }
    end

    candidates.sort_by { |c| -c[:score] }.take(3)
  end

  def generate_pinned_comment(candidate_insights)
    return nil if candidate_insights.empty?

    top = candidate_insights.first
    discussion_prompt = derive_discussion_prompt(top[:text])

    lines = [
      "Key Takeaway [#{top[:timestamp]}]:",
      "\"#{top[:text]}\""
    ]

    if candidate_insights.size > 1
      lines << ""
      lines << "Further Timestamps & Heuristics:"
      candidate_insights.drop(1).each do |ins|
        lines << "- #{ins[:timestamp]}: #{ins[:text]}"
      end
    end

    lines << ""
    lines << "Discussion: #{discussion_prompt}"
    lines.join("\n")
  end

  def generate_social_hooks(candidate_insights)
    return [] if candidate_insights.empty?

    series_tag = @asset&.media_target&.slug&.tr("-", "") || "softwarecraftsmanship"
    candidate_insights.take(2).map do |ins|
      "Takeaway from the studio: \"#{ins[:text]}\" (at #{ins[:timestamp]}). ##{series_tag} #craftsmanship #systems"
    end
  end

  def derive_discussion_prompt(insight_text)
    if insight_text =~ /trade-off/i
      "What trade-offs do you prioritize when encountering this dynamic in production?"
    elsif insight_text =~ /recovery|fail|error/i
      "How does your team design systems to minimize recovery time rather than obsessing over gatekeeping?"
    elsif insight_text =~ /craft|craftsmanship|refactor/i
      "What heuristics do you use to keep refactoring loops tight and low friction?"
    elsif insight_text =~ /decoupling|coupling|boundary|boundaries/i
      "Where do you draw the line between premature abstraction and essential decoupling?"
    else
      "How do you approach this distinction in your daily engineering practice?"
    end
  end

  # --- UTILITIES: SENTENCES & WEBVTT PARSING ---

  def extract_sentences(raw_text, cues)
    # Split text on standard sentence boundaries
    raw_sentences = raw_text.split(/(?<=[.?!])\s+/).map(&:strip).reject(&:blank?)
    return [] if raw_sentences.empty?

    total_duration = @duration_sec.positive? ? @duration_sec : (raw_text.split.size.to_f / DEFAULT_CONVERSATIONAL_WPM) * 60.0
    step_duration = total_duration / [raw_sentences.size, 1].max

    raw_sentences.each_with_index.map do |sentence_text, idx|
      timestamp = if cues.any?
                    find_matching_vtt_timestamp(sentence_text, cues) || format_timestamp(idx * step_duration)
      else
                    format_timestamp(idx * step_duration)
      end

      {
        text: sentence_text,
        timestamp: timestamp
      }
    end
  end

  def parse_vtt_cues(vtt_content)
    return [] if vtt_content.blank?

    cues = []
    current_timestamp = nil
    current_lines = []

    vtt_content.each_line do |line|
      trimmed = line.strip
      if trimmed =~ /(\d{2}:\d{2}(?::\d{2})?(?:\.\d{3})?)\s*-->\s*(\d{2}:\d{2}(?::\d{2})?(?:\.\d{3})?)/
        if current_timestamp && current_lines.any?
          cues << { timestamp: current_timestamp, text: current_lines.join(" ") }
        end
        current_timestamp = normalize_vtt_timestamp(Regexp.last_match(1))
        current_lines = []
      elsif trimmed.present? && !trimmed.start_with?("WEBVTT") && !trimmed.match?(/\A\d+\z/)
        current_lines << trimmed
      end
    end

    if current_timestamp && current_lines.any?
      cues << { timestamp: current_timestamp, text: current_lines.join(" ") }
    end

    cues
  end

  def find_matching_vtt_timestamp(sentence, cues)
    words = sentence.downcase.scan(/[a-z0-9'-]+/).take(6)
    return nil if words.empty?

    lead_phrase = words.join(" ")
    cue = cues.find { |c| c[:text].downcase.include?(lead_phrase) }
    return cue[:timestamp] if cue

    # Fallback to 3 words
    short_phrase = words.take(3).join(" ")
    cues.find { |c| c[:text].downcase.include?(short_phrase) }&.dig(:timestamp)
  end

  def normalize_vtt_timestamp(raw)
    parts = raw.split(".").first.split(":")
    if parts.size == 3 && parts.first == "00"
      "#{parts[1]}:#{parts[2]}"
    else
      parts.join(":")
    end
  end

  def format_timestamp(seconds)
    total = seconds.to_i
    mins = total / 60
    secs = total % 60
    format("%02d:%02d", mins, secs)
  end

  def clean_sentence(text)
    text.gsub("\u2014", ", ")
        .gsub(/\A(?:[A-Za-z0-9_]+(?:\s+[A-Za-z0-9_]+)?):\s*/, "")
        .gsub(/\s+/, " ")
        .strip
  end
end

ClassyClassifierService = SentimentInsightClassifierService
