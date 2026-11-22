# frozen_string_literal: true

require "net/http"
require "uri"

class VideoTitleCurationService
  Result = Struct.new(:title, :topic, :status, :reason, :source, keyword_init: true) do
    def review_required?
      status == "review_required"
    end
  end

  MINIMUM_TRANSCRIPT_WORDS = 40
  MAX_TRANSCRIPT_CHARACTERS = 12_000
  MIN_TOPIC_WORDS = 2
  MAX_TOPIC_WORDS = 9
  MODEL_REQUEST_TIMEOUT_SECONDS = 45
  # ponytail: Apple Foundation Model bridge runs on localhost:11434 outside llama-server;
  # upgrade trigger: move into PipelineConfigService.network validation if apfel becomes required.
  APFEL_CHAT_COMPLETIONS_URL = PipelineConfigService.apfel_chat_url
  APFEL_MODEL = "apple-foundationmodel"
  TITLE_WRITER_INSTRUCTIONS = <<~INSTRUCTIONS.freeze
    You are an editorial title writer for a personal media publishing system.
    The creator and solo host is Mike Hall. When the transcript describes Mike's own actions or observations, identify him as Mike; never recast him as "a man", "the man", or an anonymous speaker. Use "a man" only for a different person the transcript clearly distinguishes from Mike. If identity is uncertain, title the event or idea without assigning an anonymous person as the subject.
    Use only details supported by the transcript or producer notes. Write in clear, natural language for a human viewer.
    Prefer a concrete idea, question, decision, or named subject that the recording actually discusses.
    Avoid vague abstractions, malformed phrases, jargon, keyword lists, clickbait, and first-person opening chatter.
    Do not infer a topic from isolated words. If no clear topic is supported, return exactly REVIEW_REQUIRED.
    Return one concise topic phrase of two to nine words, in sentence case, with no series name or date. A specific proper name can be enough when it clearly identifies the recording's subject.
    Never use an em dash.
  INSTRUCTIONS

  def self.curate(**args)
    new.curate(**args)
  end

  def self.recorded_at_for(asset)
    return asset.recorded_at if asset.recorded_at.present?

    if StagingPromotionService::CAMERA_TIMESTAMP_REGEX.match?(asset.filename.to_s)
      return StagingPromotionService.parse_recording_date(asset.filename)
    end

    asset.created_at || Time.current
  end

  def self.already_curated?(asset, series_name:)
    review = asset.sidecar_data.to_h.dig("title_review").to_h
    review["status"] == "generated" && VideoTitleGenerator.canonical_title?(asset.title, series_name: series_name)
  end

  def self.awaiting_human_review?(asset)
    asset.sidecar_data.to_h.dig("title_review").to_h["status"] == "review_required"
  end

  def self.human_approved_title?(asset)
    review = asset.sidecar_data.to_h.dig("title_review").to_h
    review["status"] == "approved" && review["approved_by"].present?
  end

  def curate(transcript:, series_name:, recorded_at:, context: nil, asset_id: nil)
    words = transcript.to_s.split
    return review_result("Transcript has #{words.length} words; at least #{MINIMUM_TRANSCRIPT_WORDS} are required to identify a reliable topic.") if words.length < MINIMUM_TRANSCRIPT_WORDS

    response = apfel_topic(transcript, context)
    source = "apfel_apple_foundationmodel" if response.present?
    topic = clean_topic(response)
    return review_result("On-device title model found no supported topic.", source: source) if response.present? && topic.casecmp("REVIEW_REQUIRED").zero?

    unless valid_topic?(topic)
      response = chat.ask(prompt(transcript, context)).content
      source = "local_llm"
      topic = clean_topic(response)
    end
    return review_result("Local title models did not return a usable two-to-nine-word topic.", source: source) unless valid_topic?(topic)

    title = VideoTitleGenerator.generate(series_name: series_name, recorded_at: recorded_at, topic: topic)
    return review_result("Curated title exceeds YouTube's 100-character limit.", source: source) if title.length > VideoTitleGenerator::MAX_TITLE_LENGTH
    return review_result("Curated title matches another asset title.", source: source) if title_collision?(title, asset_id)

    Result.new(title: title, topic: topic, status: "generated", reason: nil, source: source)
  rescue StandardError => e
    Rails.logger.warn("VideoTitleCurationService: local title curation unavailable (#{e.class}).")
    review_result("Local title curation failed; add a human-written title before publishing.", source: source)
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
    ).with_instructions(TITLE_WRITER_INSTRUCTIONS)
  end

  def apfel_topic(transcript, context)
    uri = URI(APFEL_CHAT_COMPLETIONS_URL)
    http = Net::HTTP.new(uri.host, uri.port)
    http.open_timeout = 2
    http.read_timeout = MODEL_REQUEST_TIMEOUT_SECONDS
    request = Net::HTTP::Post.new(uri)
    request["Content-Type"] = "application/json"
    request.body = JSON.generate(
      model: APFEL_MODEL,
      messages: [
        { role: "system", content: TITLE_WRITER_INSTRUCTIONS },
        { role: "user", content: prompt(transcript, context) }
      ],
      temperature: 0,
      max_tokens: 100
    )

    response = http.request(request)
    return unless response.is_a?(Net::HTTPSuccess)

    JSON.parse(response.body).dig("choices", 0, "message", "content")
  rescue IOError, SystemCallError, Timeout::Error, JSON::ParserError, URI::InvalidURIError => e
    Rails.logger.info("VideoTitleCurationService: Apfel unavailable (#{e.class}); using configured local model.")
    nil
  end

  def prompt(transcript, context)
    note = context.to_s.strip
    note = note.first(1_500)
    <<~PROMPT
      Create a searchable, human-readable YouTube topic title from this transcript and the supplied context.
      Prefer the central idea over the opening sentence. Do not overstate what the speaker says.
      For Mike's own observations in solo recordings, use "Mike" by name (for example, "Mike sees ...") rather than describing him as an anonymous man. Keep other people distinct when the transcript identifies them as someone Mike observes.
      #{"Producer notes and saved description: #{note}\n" if note.present?}
      Transcript:
      #{transcript.to_s.first(MAX_TRANSCRIPT_CHARACTERS)}
    PROMPT
  end

  def clean_topic(content)
    value = content.to_s.lines.map(&:strip).reject(&:blank?).first.to_s
    value = value.sub(/\A(?:topic|title)\s*:\s*/i, "")
    value = value.gsub(/\A[\s"'`]+|[\s"'`.]+\z/, "").gsub(/\s+/, " ")
    {
      /\bai\b/i => "AI",
      /\bduckdb\b/i => "DuckDB",
      /\bsqlite\b/i => "SQLite",
      /\byoutube\b/i => "YouTube",
      /\bobs\b/i => "OBS",
      /\bdwight\s+schrute\b/i => "Dwight Schrute"
    }.each { |pattern, replacement| value = value.gsub(pattern, replacement) }
    value[0] = value[0].upcase if value[0]&.match?(/[a-z]/i)
    value
  end

  def valid_topic?(topic)
    return false if topic.blank? || topic.casecmp("REVIEW_REQUIRED").zero?
    return false if topic.match?(/[\u2014<>|\n\r]/)

    words = topic.split
    words.length.between?(MIN_TOPIC_WORDS, MAX_TOPIC_WORDS) && !topic.match?(/\A(?:I|I'm|I’ve|I have|I'm just|Looking at)\b/i)
  end

  def title_collision?(title, asset_id)
    relation = MediaAsset.where("LOWER(title) = ?", title.downcase)
    relation = relation.where.not(id: asset_id) if asset_id
    relation.exists?
  end

  def review_result(reason, source: nil)
    Result.new(title: nil, topic: nil, status: "review_required", reason: reason, source: source)
  end
end
