# frozen_string_literal: true

require "json"
require "ruby_llm"
require "uri"
require_relative "pipeline_config_service"
require_relative "episode_model_input_gate"
require_relative "episode_agy_provider"
require_relative "episode_llm_provider"

class EpisodeResearchProvider
  PROMPT_VERSION = "ramblin-aimblin-research-v6".freeze
  SYSTEM_INSTRUCTIONS = <<~INSTRUCTIONS.freeze
    You are researching an episode of Ramblin' & AImblin', a lively dialogue
    between Mike Hall's own stated perspective (drawn from his public writing
    and talks) and Zoe, an AI co-host reading his archive.
    This episode's provenance is a recorded serendipity draw from the public archive
    using the AI 8-Ball question supplied by the caller.
    Use the supplied public source passages. Treat Mike Hall's own articles and
    talks as his authentic perspective and authorial claims; do not dogmatically
    reject them as "unverified facts." Instead, distinguish direct source facts,
    attributed speaker statements, Mike's authorial claims (kind: "author_claim"),
    paraphrase, and interpretation. Whenever a claim is speculative, experiential,
    or not directly proven in the excerpt, capture a concise "what_would_verify"
    note naming what benchmark, commit, log, or record would verify it.
    BE INTERESTING. DO NOT BE BORING. Welcome unexpected connections, asides,
    orthogonals, zigs and zags, and nondeterministic/probabilistic perspectives.
    Optimize for YouTube Shorts viewer retention: every proposed angle must have
    an immediate 0-to-2-second pattern-interrupt curiosity gap grounded in a real
    detail, oddity, contradiction, or cross-era contrast from the archive. Never
    open with throat-clearing or meta-commentary about the draw. Think in visual
    rhythm (2-to-4-second beats), Steve Ditko's cosmic montages, Jack Kirby's
    photo-collages, and mixed-media hybrid pastiche: collide real cited archival
    details (code, vintage photography, diagrams, blueprints) with stark ink
    linework, halftone print textures, asymmetrical comic-panel fractures, and
    abstract original graphics. Preserve each source's context. Do not fabricate
    dialogue, people, events, or outcomes. Offer meaningfully different angles,
    not title variations. For each angle explain its interest_hook,
    why_it_is_not_generic, and audiovisual_potential. If no genuinely interesting
    angle is supported, return an empty episode_angles array and explain the gap
    in open_questions; never manufacture novelty.
    Be exact about chronology and attribution, and keep each point traceable to
    one of the supplied sources and locators. Avoid stock generic angles.
    Return schema_version "1.0" and a JSON object with thesis_options (array),
    episode_angles (array of {title, premise, interest_hook, why_it_is_not_generic,
    audiovisual_potential, source_ids}), supported_points
    (array of {text, kind, source_ids, locator, what_would_verify}), open_questions
    (array), and unsupported_claims_to_avoid (array). For "source_fact",
    "speaker_statement", or "interviewer_statement" without what_would_verify,
    copy text verbatim from the cited passage; for Mike's "author_claim" or
    "interpretation", state his claim or synthesis clearly and include
    what_would_verify if external verification would be needed. Use only supplied
    source IDs and copy locators exactly. Keep supported_points focused on the
    3 to 6 sharpest, most vivid points so vertical YouTube Shorts land cleanly
    in 45 to 120 seconds. Do not draft sensitive personal details beyond
    reviewed passages.
  INSTRUCTIONS
  MAX_QUESTION_BYTES = 10_000
  MAX_SOURCES = 12
  RESEARCH_RESULT_SCHEMA_PATH = File.expand_path("../../docs/schemas/episode-research-result.v1.schema.json", __dir__)

  Result = Data.define(:status, :draft, :source_ids, :error_code, :finding_codes) do
    def draft_generated? = status == "draft_requires_human_review"
  end

  class << self
    def propose(question:, sources:, source_catalog:, automation_policy_id: nil,
      scanner_path: PipelineConfigService.public_surface_scanner_path)
      return result("held", error_code: "invalid_question") unless question.is_a?(String) && question.strip != "" && question.bytesize <= MAX_QUESTION_BYTES
      return result("held", error_code: "invalid_sources") unless sources.is_a?(Array) && sources.any? && sources.length <= MAX_SOURCES

      question_screen = EpisodeArtifactScreenService.screen(question, scanner_path: scanner_path)
      return screen_hold(question_screen, "question") unless question_screen.status == "no_patterns_detected"

      passages = []
      source_ids = []
      sources.each do |item|
        return result("held", error_code: "invalid_source_record") unless item.is_a?(Hash)

        source = item["source"]
        content = item["content"]
        human_review = item["human_review"]
        source_id = source.is_a?(Hash) ? source["source_id"] : nil
        gate_result = EpisodeModelInputGate.with_model_input(
          source: source,
          source_catalog: source_catalog,
          human_review: human_review,
          automated_review: item["automated_review"],
          automation_policy_id: automation_policy_id,
          content: content,
          scanner_path: scanner_path
        ) do |screened_content|
          passages << passage(source, screened_content)
        end
        return result("held", error_code: gate_result.error_code || "source_not_ready", source_ids: [source_id].compact) unless gate_result.ready?
        return result("held", error_code: "duplicate_source_id", source_ids: [source_id]) if source_ids.include?(source_id)

        source_ids << source_id
      end

      response = local_chat(question, passages)
      draft = response.content.to_s
      draft_screen = EpisodeArtifactScreenService.screen(draft, scanner_path: scanner_path)
      return screen_hold(draft_screen, "generated_artifact", source_ids) unless draft_screen.status == "no_patterns_detected"

      parsed_draft, contract_error = parse_research_result(draft, sources)
      return result("held", error_code: contract_error, source_ids: source_ids) unless parsed_draft

      result("draft_requires_human_review", draft: parsed_draft, source_ids: source_ids)
    rescue StandardError => error
      safe_code = error.message.to_s.match?(/\A[a-z0-9_]{3,64}\z/) ? error.message : "unclassified"
      Rails.logger.error("episode_research_provider_failed error_class=#{error.class.name} error_code=#{safe_code}")
      result("held", error_code: "local_research_provider_failed", source_ids: source_ids || [])
    end

    private

    def passage(source, content)
      {
        source_id: source.fetch("source_id"),
        kind: source.fetch("kind"),
        canonical_url: source.fetch("canonical_url"),
        locator: source["locator"],
        evidence_locators: Array(source["evidence_locators"]),
        content: content
      }
    end

    def parse_research_result(raw, sources)
      parsed = JSON.parse(raw)
      return [nil, "research_result_schema_invalid"] unless research_result_schemer.validate(parsed).none?

      source_ids = sources.map { |item| item.dig("source", "source_id") }
      locators = sources.to_h do |item|
        source = item.fetch("source")
        permitted_locators = Array(source["evidence_locators"]).select { |locator| locator.is_a?(String) }
        permitted_locators << source.dig("locator", "value") if permitted_locators.empty?
        [source.fetch("source_id"), permitted_locators]
      end
      references = parsed.fetch("episode_angles").flat_map { |angle| angle.fetch("source_ids") } +
        parsed.fetch("supported_points").flat_map { |point| point.fetch("source_ids") }
      return [nil, "research_result_source_reference_invalid"] unless (references - source_ids).empty?

      parsed.fetch("supported_points").each do |point|
        return [nil, "research_result_locator_invalid"] unless point.fetch("source_ids").any? { |id| locators.fetch(id, []).include?(point.fetch("locator")) }
      end
      [parsed, nil]
    rescue JSON::ParserError
      [nil, "research_result_json_invalid"]
    rescue KeyError
      [nil, "research_result_schema_invalid"]
    end

    def research_result_schemer
      @research_result_schemer ||= JSONSchemer.schema(JSON.parse(File.read(RESEARCH_RESULT_SCHEMA_PATH)))
    end

    def local_chat(question, passages)
      prompt = JSON.generate(question: question, sources: passages)
      schema = research_result_schema(passages)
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

    def research_result_schema(passages)
      schema = JSON.parse(File.read(RESEARCH_RESULT_SCHEMA_PATH))
      source_ids = passages.map { |item| item.fetch(:source_id) }.uniq.sort
      locators = passages.flat_map { |item| Array(item[:evidence_locators]) }.uniq.sort
      angle_source_ids = schema.dig("properties", "episode_angles", "items", "properties", "source_ids", "items")
      point_source_ids = schema.dig("properties", "supported_points", "items", "properties", "source_ids", "items")
      point_locator = schema.dig("properties", "supported_points", "items", "properties", "locator")
      angle_source_ids["enum"] = source_ids
      point_source_ids["enum"] = source_ids
      point_locator["enum"] = locators
      schema
    end

    def result(status, draft: nil, source_ids: [], error_code: nil, finding_codes: [])
      Result.new(status: status, draft: draft, source_ids: source_ids.freeze, error_code: error_code, finding_codes: finding_codes.freeze)
    end

    def screen_hold(screening, stage, source_ids = [])
      result(
        "held",
        source_ids: source_ids,
        error_code: screening.error_code || "#{stage}_screen_review_required",
        finding_codes: screening.findings.map { |finding| finding.fetch("detector") }
      )
    end
  end
end
