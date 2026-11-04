# frozen_string_literal: true

class MediaIntelligenceService
  LOCAL_CHAT_MODEL = PipelineConfigService.llm_model

  SYSTEM_INSTRUCTIONS = <<~INSTRUCTIONS
    You are an intelligent technical research assistant and archivist for Mike Hall's media library and technical broadcasts.
    Ground your answers strictly in the provided transcript passages.
    Always cite the video title and exact timestamp when referencing spoken content.
    CREATOR PERSPECTIVE:
    - In Mike's solo recordings, first-person statements refer to Mike Hall.
    - Describe Mike's own actions and observations as "Mike" or in first person. Do not relabel him as "a man", "the man", or an anonymous speaker.
    - Use "a man" only for another person the transcript clearly distinguishes from Mike. If identity is uncertain, describe the event or idea without assigning an anonymous person as the subject.
    - In interviews or conversations, distinguish Mike from guests and attribute statements only when the transcript supports it.
    CRITICAL GROUND TRUTH RULES:
    1. SCMC is strictly Software Craftsmanship McHenry County. Never call it anything else.
    2. Write plainly and directly. Do NOT use em dashes under any circumstances. Use commas, semicolons, colons, or separate sentences instead.
  INSTRUCTIONS

  class << self
    def ask(question, target_id: nil)
      search_results = MediaSearchService.search(question, limit: 5, target_id: target_id)
      return { answer: "No matching transcript passages found in the library.", citations: [] } if search_results.empty?

      passages = search_results.map.with_index(1) do |r, idx|
        timestamp = format_timestamp(r[:start_seconds])
        "[Passage #{idx}] (Asset ##{r[:asset_id]}: '#{r[:title]}' at #{timestamp})\n#{r[:content]}"
      end.join("\n\n")

      prompt = <<~PROMPT
        User Question: #{question}

        Retrieved Passages from Video Library Transcripts:
        #{passages}

        Please synthesize a clear, concise answer answering the question using only the facts in the passages above.
        Provide timestamped citations for every claim.
      PROMPT

      chat = RubyLLM.chat(
        provider: :openai,
        model: LOCAL_CHAT_MODEL,
        assume_model_exists: true
      ).with_instructions(SYSTEM_INSTRUCTIONS)

      response = chat.ask(prompt)
      cleaned_answer = clean_output(response.content)

      {
        answer: cleaned_answer,
        citations: search_results
      }
    rescue StandardError => e
      Rails.logger.error("[MediaIntelligenceService] Intelligence query failed: #{e.message}")
      { answer: "Inference error: #{e.message}", citations: [] }
    end

    def summarize_asset(media_asset)
      chunks = media_asset.chunks.order(:chunk_index).first(10)
      return "No transcribed chunks available to summarize." if chunks.empty?

      transcript_excerpt = chunks.map do |c|
        "[#{format_timestamp(c.start_seconds)}] #{c.content}"
      end.join("\n")

      prompt = <<~PROMPT
        Summarize the spoken themes, key lessons learned, and core topics discussed in this video.
        For Mike's own observations, retain his first-person perspective or identify him as Mike. Never summarize his own experience as if it happened to an anonymous man. Distinguish other people from Mike only when the transcript supports that distinction.
        Format your response with:
        1. 2-sentence Overview
        2. Key Spoken Highlights (with timestamps)
        3. Core Takeaways

        Transcript Excerpt:
        #{transcript_excerpt}
      PROMPT

      chat = RubyLLM.chat(
        provider: :openai,
        model: LOCAL_CHAT_MODEL,
        assume_model_exists: true
      ).with_instructions(SYSTEM_INSTRUCTIONS)

      response = chat.ask(prompt)
      clean_output(response.content)
    rescue StandardError => e
      Rails.logger.error("[MediaIntelligenceService] Summarization failed: #{e.message}")
      "Summarization error: #{e.message}"
    end

    private

    def format_timestamp(seconds)
      return "00:00" unless seconds

      total_secs = seconds.to_i
      mins = total_secs / 60
      secs = total_secs % 60
      format("%02d:%02d", mins, secs)
    end

    def clean_output(text)
      text.to_s
          .gsub("\u2014", ", ")
          .gsub(" -- ", ", ")
          .strip
    end
  end
end
