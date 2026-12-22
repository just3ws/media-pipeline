# frozen_string_literal: true

require "rails_helper"
require_relative "../../app/services/episode_writing_provider"

RSpec.describe EpisodeWritingProvider do
  let(:claims) { [{ "claim_id" => "claim-001", "text" => "A reviewed observation.", "kind" => "source_fact" }] }
  let(:source_inputs) do
    [{ "source" => { "source_id" => "source-001" }, "content" => "Reviewed public passage", "human_review" => {} }]
  end
  let(:clean_screen) do
    EpisodeArtifactScreenService::Result.new(status: "no_patterns_detected", findings: [], error_code: nil)
  end
  let(:draft) do
    {
      article_intro: "A framing question for the reader.",
      article_treatments: [{ claim_id: "claim-001", text: "The reviewed observation, expressed clearly." }],
      script_opening: "What does this observation leave open?",
      script_treatments: [{ claim_id: "claim-001", text: "Here is the observation to examine." }],
      closing: "What would you investigate next?"
    }
  end

  before do
    allow(EpisodeLlmProvider).to receive(:selected?).and_return(false)
    allow(PipelineConfigService).to receive(:llm_endpoint).and_return("http://127.0.0.1:11500/v1")
    allow(PipelineConfigService).to receive(:llm_model).and_return("local-model")
    allow(EpisodeModelInputGate).to receive(:with_model_input) do |**args, &block|
      block.call(args.fetch(:content))
      EpisodeModelInputGate::Result.new(status: "ready_for_model_input", error_code: nil, finding_codes: [])
    end
    allow(EpisodeArtifactScreenService).to receive(:screen).and_return(clean_screen)
  end

  it "keeps the spoken short linear while allowing the visuals to get weird" do
    instructions = described_class::SYSTEM_INSTRUCTIONS.gsub(/\s+/, " ")

    expect(instructions).to include("hook -> plain-language setup -> specific evidence -> what it means -> a conclusion")
    expect(instructions).to include("The visuals may zigzag; the narration must retain its throughline.")
    expect(instructions).to include("never put stage directions in spoken text")
  end

  it "uses the local model and accepts only a complete claim-linked writing result" do
    chat = instance_double("RubyLLM::Chat")
    expect(RubyLLM).to receive(:chat).with(provider: :openai, model: "local-model", assume_model_exists: true).and_return(chat)
    expect(chat).to receive(:with_instructions).with(described_class::SYSTEM_INSTRUCTIONS).and_return(chat)
    expect(chat).to receive(:with_schema) do |schema|
      expect(schema.dig(:properties, :article_treatments, :items, :properties, :claim_id, :enum)).to eq(["claim-001"])
      expect(schema.dig(:properties, :script_treatments, :items, :properties, :claim_id, :enum)).to eq(["claim-001"])
      chat
    end
    expect(chat).to receive(:ask) { |prompt|
      expect(prompt).to include("Reviewed public passage", "claim-001")
      Struct.new(:content).new(JSON.generate(draft))
    }

    result = described_class.write(
      question: "What remains unresolved?", angle: { "title" => "An open question" }, claims: claims,
      source_inputs: source_inputs, source_catalog: {}, scanner_path: "/synthetic/scanner"
    )

    expect(result).to be_ready
    expect(result.draft.fetch("article_treatments").first.fetch("claim_id")).to eq("claim-001")
  end

  it "rejects writing that drops or invents evidence claim IDs" do
    invalid = draft.merge(article_treatments: [{ claim_id: "claim-invented", text: "Unlinked prose." }])
    chat = instance_double("RubyLLM::Chat")
    allow(RubyLLM).to receive(:chat).and_return(chat)
    allow(chat).to receive(:with_instructions).and_return(chat)
    allow(chat).to receive(:with_schema).and_return(chat)
    allow(chat).to receive(:ask).and_return(Struct.new(:content).new(JSON.generate(invalid)))

    result = described_class.write(
      question: "What remains unresolved?", angle: { "title" => "An open question" }, claims: claims,
      source_inputs: source_inputs, source_catalog: {}, scanner_path: "/synthetic/scanner"
    )

    expect(result.status).to eq("held")
    expect(result.error_code).to eq("writing_result_contract_failed")
    expect(result.draft).to be_nil
  end

  it "does not send reviewed content to a remote endpoint" do
    allow(PipelineConfigService).to receive(:llm_endpoint).and_return("https://api.example.test/v1")
    expect(RubyLLM).not_to receive(:chat)

    result = described_class.write(
      question: "What remains unresolved?", angle: { "title" => "An open question" }, claims: claims,
      source_inputs: source_inputs, source_catalog: {}, scanner_path: "/synthetic/scanner"
    )

    expect(result.status).to eq("held")
    expect(result.error_code).to eq("local_writing_provider_failed")
  end
end
