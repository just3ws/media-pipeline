# frozen_string_literal: true

require "digest"
require "tmpdir"
require_relative "../../app/services/episode_research_provider"

RSpec.describe EpisodeResearchProvider do
  around do |example|
    Dir.mktmpdir("episode-research-provider") do |directory|
      @scanner_path = File.join(directory, "audit_public_surface.rb")
      File.write(@scanner_path, "# synthetic scanner\n")
      example.run
    end
  end

  let(:content) { "Synthetic reviewed source passage" }
  let(:source) do
    {
      "source_id" => "source-article-001",
      "kind" => "article",
      "canonical_url" => "https://www.just3ws.com/2020/01/02/example/",
      "visibility" => "public",
      "rights" => "not_applicable",
      "consent" => "not_applicable",
      "locator" => { "type" => "public_record", "value" => "https://www.just3ws.com/2020/01/02/example/" },
      "evidence_locators" => ["passage:1@sha256:#{Digest::SHA256.hexdigest(content.b)}"],
      "source_screen" => {
        "status" => "clear", "reviewer_id" => "reviewer-1", "reviewer_kind" => "human",
        "reviewed_at" => "2026-11-18T12:00:00Z", "policy_ids" => ["public-source-v1"],
        "content_sha256" => Digest::SHA256.hexdigest(content.b)
      }
    }
  end
  let(:source_catalog) do
    {
      "schema_version" => "1.0", "snapshot_id" => "catalog-test-001", "refreshed_at" => "2026-11-18T12:00:00Z",
      "sources" => [source.slice("source_id", "kind", "canonical_url", "visibility", "rights", "consent").merge(
        "eligibility" => "approved", "approved_by" => "reviewer-1", "approved_at" => "2026-11-18T12:00:00Z",
        "approval_policy_ids" => ["public-source-v1"]
      )]
    }
  end
  let(:review) do
    {
      "source_id" => source.fetch("source_id"), "status" => "clear", "reviewer_kind" => "human",
      "reviewed_at" => "2026-11-18T12:00:00Z", "policy_ids" => ["public-source-v1"],
      "content_sha256" => Digest::SHA256.hexdigest(content.b)
    }
  end
  let(:input) { { "source" => source, "content" => content, "human_review" => review } }

  before do
    allow(EpisodeLlmProvider).to receive(:selected?).and_return(false)
    allow(PipelineConfigService).to receive(:llm_endpoint).and_return("http://127.0.0.1:11500/v1")
    allow(PipelineConfigService).to receive(:llm_model).and_return("local-model")
    allow(Open3).to receive(:capture3).and_return([
      JSON.generate(status: "no_patterns_detected", findings: []), "",
      instance_double(Process::Status, exitstatus: 0)
    ])
  end

  it "calls the configured local model only after all source gates pass" do
    chat = instance_double("RubyLLM::Chat")
    response = Struct.new(:content).new(JSON.generate(
      schema_version: "1.0",
      thesis_options: ["A source-grounded hypothesis"],
      episode_angles: [{ title: "An episode angle", premise: "A premise from the reviewed source.", source_ids: [source.fetch("source_id")] }],
      supported_points: [{
        text: "A supported point from the passage.", kind: "source_fact", source_ids: [source.fetch("source_id")],
        locator: source.fetch("evidence_locators").first
      }],
      open_questions: [], unsupported_claims_to_avoid: []
    ))
    expect(RubyLLM).to receive(:chat).with(provider: :openai, model: "local-model", assume_model_exists: true).and_return(chat)
    expect(chat).to receive(:with_instructions).with(described_class::SYSTEM_INSTRUCTIONS).and_return(chat)
    expect(chat).to receive(:with_schema) do |schema|
      locators = schema.dig("properties", "supported_points", "items", "properties", "locator", "enum")
      source_ids = schema.dig("properties", "supported_points", "items", "properties", "source_ids", "items", "enum")
      expect(locators).to eq(source.fetch("evidence_locators"))
      expect(source_ids).to eq([source.fetch("source_id")])
      chat
    end
    expect(chat).to receive(:ask) do |prompt|
      expect(prompt).to include(content)
      expect(prompt).to include(source.fetch("source_id"))
      response
    end

    result = described_class.propose(
      question: "What is the overlooked lesson?",
      sources: [input],
      source_catalog: source_catalog,
      scanner_path: @scanner_path
    )

    expect(result.status).to eq("draft_requires_human_review")
    expect(result.draft_generated?).to be(true)
    expect(result.draft.fetch("schema_version")).to eq("1.0")
    expect(result.draft.fetch("supported_points").first.fetch("locator")).to eq(source.fetch("evidence_locators").first)
    expect(result.source_ids).to eq([source.fetch("source_id")])
  end

  it "does not invoke the provider when any selected source fails the gate" do
    denied = source_catalog
    denied.fetch("sources").first["eligibility"] = "candidate"
    expect(RubyLLM).not_to receive(:chat)

    result = described_class.propose(
      question: "Suggest an episode",
      sources: [input],
      source_catalog: denied,
      scanner_path: @scanner_path
    )

    expect(result.status).to eq("held")
    expect(result.error_code).to eq("source_not_catalog_approved")
    expect(result.source_ids).to eq([source.fetch("source_id")])
  end

  it "rejects non-loopback provider configuration without sending content" do
    allow(PipelineConfigService).to receive(:llm_endpoint).and_return("https://api.example.test/v1")
    expect(RubyLLM).not_to receive(:chat)

    result = described_class.propose(
      question: "Suggest an episode",
      sources: [input],
      source_catalog: source_catalog,
      scanner_path: @scanner_path
    )

    expect(result.status).to eq("held")
    expect(result.error_code).to eq("local_research_provider_failed")
  end

  it "does not send a flagged research question or selected source to the provider" do
    finding = JSON.generate(status: "review_required", findings: [{ detector: "private-context-marker", category: "private-context", risk: "high" }])
    process = instance_double(Process::Status, exitstatus: 2)
    allow(Open3).to receive(:capture3).and_return([finding, "", process])
    expect(RubyLLM).not_to receive(:chat)

    result = described_class.propose(
      question: "Synthetic private question",
      sources: [input],
      source_catalog: source_catalog,
      scanner_path: @scanner_path
    )

    expect(result.status).to eq("held")
    expect(result.finding_codes).to eq(["private-context-marker"])
    expect(result.draft).to be_nil
  end

  it "holds a flagged generated draft without returning its text" do
    clean = JSON.generate(status: "no_patterns_detected", findings: [])
    finding = JSON.generate(status: "review_required", findings: [{ detector: "personal-data-marker", category: "personal-data", risk: "medium" }])
    process_clean = instance_double(Process::Status, exitstatus: 0)
    process_finding = instance_double(Process::Status, exitstatus: 2)
    allow(Open3).to receive(:capture3).and_return([clean, "", process_clean], [clean, "", process_clean], [finding, "", process_finding])
    chat = instance_double("RubyLLM::Chat")
    response = Struct.new(:content).new("Synthetic flagged draft text")
    allow(RubyLLM).to receive(:chat).and_return(chat)
    allow(chat).to receive(:with_instructions).and_return(chat)
    allow(chat).to receive(:with_schema).and_return(chat)
    allow(chat).to receive(:ask).and_return(response)

    result = described_class.propose(
      question: "What is the overlooked lesson?",
      sources: [input],
      source_catalog: source_catalog,
      scanner_path: @scanner_path
    )

    expect(result.status).to eq("held")
    expect(result.finding_codes).to eq(["personal-data-marker"])
    expect(result.draft).to be_nil
  end

  it "holds structured output that invents a source ID or passage locator" do
    response_body = JSON.generate(
      schema_version: "1.0", thesis_options: [],
      episode_angles: [{ title: "Angle", premise: "Premise", source_ids: ["source-invented-999"] }],
      supported_points: [{ text: "Claim", kind: "source_fact", source_ids: [source.fetch("source_id")], locator: "https://example.invalid/fake" }],
      open_questions: [], unsupported_claims_to_avoid: []
    )
    process_clean = instance_double(Process::Status, exitstatus: 0)
    allow(Open3).to receive(:capture3).and_return([
      JSON.generate(status: "no_patterns_detected", findings: []), "", process_clean
    ])
    chat = instance_double("RubyLLM::Chat")
    allow(RubyLLM).to receive(:chat).and_return(chat)
    allow(chat).to receive(:with_instructions).and_return(chat)
    allow(chat).to receive(:with_schema).and_return(chat)
    allow(chat).to receive(:ask).and_return(Struct.new(:content).new(response_body))

    result = described_class.propose(
      question: "What is the overlooked lesson?",
      sources: [input],
      source_catalog: source_catalog,
      scanner_path: @scanner_path
    )

    expect(result.status).to eq("held")
    expect(result.error_code).to eq("research_result_source_reference_invalid")
    expect(result.draft).to be_nil
  end
end
