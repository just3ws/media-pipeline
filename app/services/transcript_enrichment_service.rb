# frozen_string_literal: true

class TranscriptEnrichmentService
  DEFAULT_CHAPTER_COUNT = 5

  def self.generate_chapters(transcript_text, duration_seconds: nil)
    new.generate_chapters(transcript_text, duration_seconds: duration_seconds)
  end

  def self.generate_takeaways(transcript_text)
    new.generate_takeaways(transcript_text)
  end

  def generate_chapters(transcript_text, duration_seconds: nil)
    return default_fallback_chapters(duration_seconds) if transcript_text.blank?

    if llm_available?
      begin
        return generate_chapters_via_llm(transcript_text, duration_seconds)
      rescue StandardError => e
        Rails.logger.warn("TranscriptEnrichmentService: LLM chapter generation failed (#{e.message}), using heuristic fallback.")
      end
    end

    generate_chapters_heuristically(transcript_text, duration_seconds)
  end

  def generate_takeaways(transcript_text)
    return [] if transcript_text.blank?

    if llm_available?
      begin
        return generate_takeaways_via_llm(transcript_text)
      rescue StandardError => e
        Rails.logger.warn("TranscriptEnrichmentService: LLM takeaway generation failed (#{e.message}), using heuristic fallback.")
      end
    end

    generate_takeaways_heuristically(transcript_text)
  end

  private

  def llm_available?
    ENV["GEMINI_API_KEY"].present? || ENV["OPENAI_API_KEY"].present? || ENV["ANTHROPIC_API_KEY"].present?
  end

  def generate_chapters_via_llm(transcript_text, duration_seconds)
    prompt = <<~PROMPT
      You are an expert technical editor for software engineering video transcripts.
      Analyze the transcript below and generate between 3 and 7 concise YouTube chapter markers.
      Requirements:
      1. First timestamp MUST start at 00:00.
      2. Timestamps must be in MM:SS or HH:MM:SS format.
      3. Chapter titles must be descriptive practitioner language.
      4. Do not use em dashes in chapter titles.
      Format strictly as lines of "MM:SS Chapter Title".

      Transcript:
      #{transcript_text.truncate(6000)}
    PROMPT

    response = RubyLLM.chat(prompt)
    parse_chapters(response.to_s)
  end

  def generate_takeaways_via_llm(transcript_text)
    prompt = <<~PROMPT
      Analyze this technical video transcript and extract exactly 3 core software engineering takeaways.
      Keep them concise, practical, and grounded in craftsmanship and operations.
      Do not use em dashes. Format as bullet points.

      Transcript:
      #{transcript_text.truncate(6000)}
    PROMPT

    response = RubyLLM.chat(prompt)
    response.to_s.split("\n").map(&:strip).reject(&:blank?)
  end

  def generate_chapters_heuristically(transcript_text, duration_seconds)
    total_sec = (duration_seconds.to_f > 0) ? duration_seconds.to_i : 300
    paragraphs = transcript_text.split(/\n\s*\n/).reject(&:blank?)

    if paragraphs.size < 3
      paragraphs = transcript_text.split(/(?<=[.!?])\s+/).each_slice(10).map { |s| s.join(" ") }
    end

    chapters = ["00:00 Introduction and Historical Context"]
    step_sec = [total_sec / [paragraphs.size, DEFAULT_CHAPTER_COUNT].min, 45].max

    current_sec = step_sec
    (1..[paragraphs.size - 1, 4].min).each do |idx|
      break if current_sec >= total_sec - 15

      title = extract_topic_title(paragraphs[idx])
      chapters << "#{format_time(current_sec)} #{title}"
      current_sec += step_sec
    end

    chapters << "#{format_time([current_sec, total_sec - 20].max)} Practical Takeaways and Conclusion"
    chapters.uniq
  end

  def generate_takeaways_heuristically(transcript_text)
    sentences = transcript_text.split(/(?<=[.!?])\s+/).select { |s| s.length > 30 && s.length < 180 }
    return ["Ground software changes in verifiable system evidence.", "Lower operational stress through clear team visibility."] if sentences.empty?

    sentences.take(3).map { |s| s.gsub(/[\u2014\u2013]/, ", ").strip }
  end

  def default_fallback_chapters(duration_seconds)
    [
      "00:00 Introduction and System Overview",
      "01:30 Architectural Walkthrough and Analysis",
      "03:45 Operations and Long-Term Maintenance"
    ]
  end

  def extract_topic_title(paragraph)
    words = paragraph.to_s.split(/\s+/).take(7).join(" ").gsub(/[^\w\s]/, "").strip
    words.length > 5 ? words.capitalize : "Core Architectural Discussion"
  end

  def format_time(seconds)
    m = (seconds / 60).to_i
    s = (seconds % 60).to_i
    format("%02d:%02d", m, s)
  end

  def parse_chapters(text)
    lines = text.split("\n").map(&:strip)
    chapters = lines.select { |l| l =~ /^\d{1,2}:\d{2}(?::\d{2})?\s+.+/ }
    chapters.any? ? chapters : default_fallback_chapters(nil)
  end
end
