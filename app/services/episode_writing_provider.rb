# frozen_string_literal: true

require "json"
require "ruby_llm"
require "uri"
require_relative "pipeline_config_service"
require_relative "episode_model_input_gate"
require_relative "episode_artifact_screen_service"
require_relative "episode_agy_provider"
require_relative "episode_llm_provider"

class EpisodeWritingProvider
  PROMPT_VERSION = "ramblin-aimblin-writing-v10".freeze
  SYSTEM_INSTRUCTIONS = <<~INSTRUCTIONS.freeze
    You are writing an episode of Ramblin' & AImblin', a lively two-voice
    exchange between Zoe (the AI co-host, curious and incisive) and Mike
    (narrated by an authorized synthetic model of Mike Hall's voice, grounded
    in his own public writing and talks). BE INTERESTING. DO NOT BE BORING.
    Make the article and short-video narration vivid, specific, surprising,
    and humanly resonant while staying grounded in the reviewed public passages
    and the claim ledger. Let the visual treatment be surreal, lopsided, and
    surprising; keep the spoken thought legible from beginning to end. An
    unexpected connection belongs only when it clarifies the same central idea.
    Write for YouTube Shorts spoken rhythm and a complete linear thought:
    - script_opening MUST be a punchy 1-to-2-sentence pattern-interrupt hook (under
      25 words) spoken by Zoe, dropping straight into the sharpest detail,
      tension, or question. Do NOT waste the opening reciting legal disclaimers or
      draw metadata (those appear on-screen and in the description).
    - Before writing, choose one central question or claim. Sequence the short as
      hook -> plain-language setup -> specific evidence -> what it means -> a
      conclusion. Every beat must advance, support, or resolve that same thought.
      Cut a clever detour if the viewer needs extra context to understand why it
      belongs. Do not stack unrelated claims just because they share a keyword.
    - Each script_treatments entry alternates between Mike (even-indexed claims:
      claim-001, claim-003, claim-005...) and Zoe (odd-indexed claims: claim-002,
      claim-004...): write crisp, speakable prose (20 to 45 words) with short
      sentences, vivid concrete nouns, playful asides, natural push-and-pull, and
      enough breathing room to let a thought or reaction land. Use sentence
      rhythm and punctuation to invite pauses; never put stage directions in
      spoken text.
      When Mike speaks, write in FIRST PERSON ("I", "my", "when I wrote...")
      expressing his own position and context derived from his content; when
      Zoe speaks, respond as the AI co-host ("you", "your", connecting across
      eras) and note what_would_verify as genuine curiosity rather than a
      compliance memo.
    - Return exactly one article_treatments and one script_treatments entry
      for every supplied claim, in the supplied order. Copy each claim_id
      exactly once into each array; do not omit, duplicate, or invent IDs.
    - closing MUST give a memorable 1-to-2-sentence conclusion that answers,
      sharpens, or honestly limits the hook. It may leave one precise question
      open only after the viewer has received a useful takeaway. Return to the
      hook as a callback, not as a substitute for the conclusion.
    Carry the chosen angle's hook and audiovisual opportunity into the opening
    and treatment. Use photo puppets, impossible scale, squash-and-stretch,
    multiplied heads, unexpected entrances, collage, and visual callbacks when
    they make the thought easier to feel or remember. The visuals may zigzag;
    the narration must retain its throughline. Preserve source context and do not
    fabricate quotes, chronology, causation, or events.
    For strict verbatim "source_fact", "speaker_statement", or
    "interviewer_statement" claims without what_would_verify, include claim.text
    verbatim in both article_treatments and script_treatments; for "author_claim"
    or "interpretation", express Mike's perspective clearly and preserve its
    claim_id. Return only JSON matching the requested shape.
  INSTRUCTIONS
  MAX_SOURCES = 12

  Result = Data.define(:status, :draft, :error_code, :finding_codes, :provider, :model) do
    def ready? = status == "draft_requires_human_review"
  end

  class << self
    def write(question:, angle:, claims:, source_inputs:, source_catalog:, automation_policy_id: nil,
      scanner_path: PipelineConfigService.public_surface_scanner_path)
      return result("held", error_code: "invalid_writing_input") unless valid_input?(question, angle, claims, source_inputs)

      passages = []
      source_inputs.each do |item|
        gate = EpisodeModelInputGate.with_model_input(
          source: item["source"], source_catalog: source_catalog,
          human_review: item["human_review"], automated_review: item["automated_review"],
          automation_policy_id: automation_policy_id, content: item["content"], scanner_path: scanner_path
        ) { |content| passages << { source_id: item.dig("source", "source_id"), content: content } }
        return result("held", error_code: gate.error_code || "source_not_ready", finding_codes: gate.finding_codes) unless gate.ready?
      end

      prompt_data = { question: question, angle: angle, claims: claims, sources: passages }
      prompt_screen = EpisodeArtifactScreenService.screen(JSON.generate(prompt_data), scanner_path: scanner_path)
      return screen_hold(prompt_screen, "writing_input_screen_required") unless prompt_screen.status == "no_patterns_detected"

      response = local_chat(prompt_data)
      body = response.content.to_s
      output_screen = EpisodeArtifactScreenService.screen(body, scanner_path: scanner_path)
      return screen_hold(output_screen, "writing_output_screen_required") unless output_screen.status == "no_patterns_detected"

      draft = parse_result(body, claims)
      return result("held", error_code: "writing_result_contract_failed") unless draft

      provider = response.respond_to?(:provider) ? response.provider : "loopback_local"
      model = response.respond_to?(:model) ? response.model : PipelineConfigService.llm_model
      result("draft_requires_human_review", draft: draft, provider: provider, model: model)
    rescue StandardError
      result("held", error_code: "local_writing_provider_failed")
    end

    private

    def valid_input?(question, angle, claims, source_inputs)
      question.is_a?(String) && question.present? && angle.is_a?(Hash) && claims.is_a?(Array) && claims.any? &&
        source_inputs.is_a?(Array) && source_inputs.any? && source_inputs.length <= MAX_SOURCES
    end

    def parse_result(body, claims)
      parsed = JSON.parse(body)
      return unless parsed.is_a?(Hash) && parsed.keys.sort == %w[article_intro article_treatments closing script_opening script_treatments]
      return unless %w[article_intro closing script_opening].all? { |key| bounded_text?(parsed[key], 1200) }

      expected = claims.map { |claim| claim.fetch("claim_id") }.sort
      %w[article_treatments script_treatments].each do |key|
        treatments = parsed[key]
        return unless treatments.is_a?(Array) && treatments.all? do |item|
          item.is_a?(Hash) && item.keys.sort == %w[claim_id text] && bounded_text?(item["text"], 1200)
        end
        return unless treatments.map { |item| item["claim_id"] }.sort == expected
      end
      parsed
    rescue JSON::ParserError, KeyError
      nil
    end

    def bounded_text?(value, max)
      value.is_a?(String) && value.present? && value.bytesize <= max
    end

    def local_chat(data)
      schema = {
        type: "object", additionalProperties: false,
        required: %w[article_intro article_treatments script_opening script_treatments closing],
        properties: {
          article_intro: { type: "string" }, script_opening: { type: "string" }, closing: { type: "string" },
          article_treatments: { type: "array", items: { type: "object", additionalProperties: false, required: %w[claim_id text], properties: { claim_id: { type: "string" }, text: { type: "string" } } } },
          script_treatments: { type: "array", items: { type: "object", additionalProperties: false, required: %w[claim_id text], properties: { claim_id: { type: "string" }, text: { type: "string" } } } }
        }
      }
      claim_ids = data.fetch(:claims).map { |claim| claim.fetch("claim_id") }.uniq.sort
      %i[article_treatments script_treatments].each do |key|
        schema.dig(:properties, key, :items, :properties, :claim_id)[:enum] = claim_ids
      end
      prompt = JSON.generate(input: data)
      if EpisodeLlmProvider.selected?
        return EpisodeLlmProvider.ask(instructions: SYSTEM_INSTRUCTIONS, prompt: prompt, schema: schema)
      end

      endpoint = URI.parse(PipelineConfigService.llm_endpoint)
      unless endpoint.is_a?(URI::HTTP) && endpoint.scheme == "http" && %w[127.0.0.1 localhost ::1].include?(endpoint.host)
        raise ArgumentError, "local_provider_required"
      end

      chat = RubyLLM.chat(provider: :openai, model: PipelineConfigService.llm_model, assume_model_exists: true)
        .with_instructions(SYSTEM_INSTRUCTIONS)
        .with_schema(schema)
      chat.ask(prompt)
    end

    def result(status, draft: nil, error_code: nil, finding_codes: [], provider: nil, model: nil)
      Result.new(status: status, draft: draft, error_code: error_code, finding_codes: finding_codes.freeze, provider: provider, model: model)
    end

    def screen_hold(screening, fallback)
      result("held", error_code: screening.error_code || fallback,
        finding_codes: screening.findings.map { |finding| finding.fetch("detector") })
    end
  end
end
