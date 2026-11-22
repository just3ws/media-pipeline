# frozen_string_literal: true

require "json"
require "ruby_llm"
require "uri"
require_relative "pipeline_config_service"
require_relative "episode_model_input_gate"
require_relative "episode_artifact_screen_service"
require_relative "episode_agy_provider"

class EpisodeWritingProvider
  PROMPT_VERSION = "ramblin-aimblin-writing-v7".freeze
  SYSTEM_INSTRUCTIONS = <<~INSTRUCTIONS.freeze
    You are writing the machine perspective of Ramblin' & AImblin', not Mike Hall's
    personal voice. Never claim Mike's memories, feelings, or life experience. The
    narration uses two distinct synthetic voices (an Archivist and a Skeptic) and
    must never imitate a real person's voice. State that this is the AI's reading
    of sources selected by the recorded AI 8-Ball serendipity draw. BE INTERESTING.
    DO NOT BE BORING. Make the article and short-video narration vivid, specific,
    surprising, and humanly resonant while staying grounded in reviewed public
    passages and the claim ledger.
    Write for YouTube Shorts spoken rhythm:
    - script_opening MUST be a punchy 1-to-2-sentence pattern-interrupt hook (under
      25 words) spoken by the Archivist, dropping straight into the sharpest detail,
      tension, or question. Do NOT waste the opening reciting legal disclaimers or
      draw metadata (those appear on-screen and in the description).
    - Each script_treatments entry alternates between Archivist and Skeptic: write
      crisp, speakable prose (20 to 45 words) with short sentences, vivid concrete
      nouns, playful asides, and natural push-and-pull where the Skeptic tests the
      evidence boundary without sounding like a compliance memo.
    - closing MUST deliver a memorable 1-to-2-sentence payoff or open question that
      loops back to the hook and invites viewers to check the companion article.
    It should feel like an AI thinking aloud on a walk, not a polished explainer
    or compliance memo. The machine may admit what it cannot know and say when
    it has overread a phrase. Carry the chosen angle's hook and audiovisual
    opportunity into the opening and treatment; channel Steve Ditko's montages,
    Jack Kirby's photo-collages, and transcendent hybrid pastiche (colliding
    archival artifacts, stark ink panels, halftone textures, and surreal visual
    metaphors) over generic stock imagery. Preserve source context.
    Keep the narrator unmistakably separate from Mike: do not use first-person
    singular autobiographical wording, memories, feelings, health or career
    experiences. Refer to "this machine," "the narrator," or "the archive."
    Express uncertainty as an evidence boundary: "the post announces a live
    broadcast; the reviewed sources do not establish whether it aired."
    Avoid recollection language such as "I remember," "I felt," or "back when."
    Do not fabricate dialogue, novelty, causation, or outcomes; do not use clickbait.
    Do not add facts, dates, motives, outcomes, or biographical details. Treat each claim as unverified and preserve its claim_id.
    CRITICAL VERIFICATION RULE: For every claim whose kind is NOT "interpretation", BOTH its article_treatments text AND its script_treatments text MUST contain the exact claim.text substring verbatim (character-for-character), woven naturally into the Archivist or Skeptic commentary. Do not invent any other direct quotation.
    Keep interpretations explicitly tentative. Return only JSON matching the requested shape.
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
      if EpisodeAgyProvider.enabled?
        return EpisodeAgyProvider.ask(instructions: SYSTEM_INSTRUCTIONS, prompt: prompt, schema: schema)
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
