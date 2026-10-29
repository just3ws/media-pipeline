# frozen_string_literal: true

class VideoTitleCurationService
  Result = Struct.new(:title, :topic, :status, :reason, keyword_init: true) do
    def review_required?
      status == "review_required"
    end
  end

  MINIMUM_TRANSCRIPT_WORDS = 40
  MAX_TRANSCRIPT_CHARACTERS = 12_000
  MAX_TOPIC_WORDS = 10
  MODEL_REQUEST_TIMEOUT_SECONDS = 45

  def self.curate(**args)
    new.curate(**args)
  end

  def curate(transcript:, series_name:, recorded_at:, context: nil, asset_id: nil)
    words = transcript.to_s.split
    return review_result("Transcript has #{words.length} words; at least #{MINIMUM_TRANSCRIPT_WORDS} are required to identify a reliable topic.") if words.length < MINIMUM_TRANSCRIPT_WORDS

    response = chat.ask(prompt(transcript, context))
    topic = clean_topic(response.content)
    return review_result("Local title model did not return a usable topic.") unless valid_topic?(topic)

    title = VideoTitleGenerator.generate(series_name: series_name, recorded_at: recorded_at, topic: topic)
    return review_result("Curated title exceeds YouTube's 100-character limit.") if title.length > VideoTitleGenerator::MAX_TITLE_LENGTH
    return review_result("Curated title matches another asset title.") if title_collision?(title, asset_id)

    Result.new(title: title, topic: topic, status: "generated", reason: nil)
  rescue StandardError => e
    Rails.logger.warn("VideoTitleCurationService: local title curation unavailable (#{e.class}).")
    review_result("Local title curation failed; add a human-written title before publishing.")
  end

  private

  def chat
    context = RubyLLM.context do |config|
      config.request_timeout = MODEL_REQUEST_TIMEOUT_SECONDS
      config.max_retries = 0
    end
    context.chat(
      provider: :openai,
      model: PipelineConfigService.llm_model,
      assume_model_exists: true
    ).with_instructions(<<~INSTRUCTIONS)
      You are an editorial title writer for a personal media publishing system.
      Follow the supplied series context. Use only details supported by the transcript or notes.
      Write plainly, respectfully, and specifically.
      Do not invent context, use clickbait, quote an incomplete opening sentence, or title the video with first-person chatter.
      Return one concise topic phrase of three to ten words, in sentence case, with no series name or date.
      If the material has no clear topic, return exactly REVIEW_REQUIRED.
      Never use an em dash.
    INSTRUCTIONS
  end

  def prompt(transcript, context)
    note = context.to_s.strip
    note = note.first(1_500)
    <<~PROMPT
      Create a searchable, human-readable YouTube topic title from this transcript.
      Prefer the central idea over the opening sentence. Do not overstate what the speaker says.
      #{"Producer notes: #{note}\n" if note.present?}
      Transcript:
      #{transcript.to_s.first(MAX_TRANSCRIPT_CHARACTERS)}
    PROMPT
  end

  def clean_topic(content)
    value = content.to_s.lines.map(&:strip).reject(&:blank?).first.to_s
    value = value.sub(/\A(?:topic|title)\s*:\s*/i, "")
    value = value.gsub(/\A[\s"'`]+|[\s"'`.]+\z/, "").gsub(/\s+/, " ")
    value
  end

  def valid_topic?(topic)
    return false if topic.blank? || topic.casecmp("REVIEW_REQUIRED").zero?
    return false if topic.match?(/[\u2014<>|\n\r]/)

    words = topic.split
    words.length.between?(3, MAX_TOPIC_WORDS) && !topic.match?(/\A(?:I|I'm|I’ve|I have|I'm just|Looking at)\b/i)
  end

  def title_collision?(title, asset_id)
    relation = MediaAsset.where("LOWER(title) = ?", title.downcase)
    relation = relation.where.not(id: asset_id) if asset_id
    relation.exists?
  end

  def review_result(reason)
    Result.new(title: nil, topic: nil, status: "review_required", reason: reason)
  end
end
