# frozen_string_literal: true

require "rails_helper"

RSpec.describe EpisodeAutomatedSourceReviewService do
  let(:source_id) { "source-#{"a" * 64}" }
  let(:content) { "A public passage by Mike about building a local developer community." }
  let(:content_sha256) { Digest::SHA256.hexdigest(content.b) }
  let(:source) do
    {
      "source_id" => source_id, "kind" => "article",
      "canonical_url" => "https://www.just3ws.com/2020/01/02/example/",
      "content_revision" => "revision-1", "visibility" => "public", "eligibility" => "approved",
      "rights" => "cleared", "consent" => "not_applicable"
    }
  end
  let(:catalog) do
    {
      "schema_version" => "1.0", "snapshot_id" => "catalog-review-1",
      "refreshed_at" => "2026-11-18T12:00:00Z", "sources" => [source]
    }
  end
  let(:catalog_store) { double(read: catalog) }
  let(:storage_root) { Dir.mktmpdir("episode-automated-source-review") }
  let(:content_store) { EpisodeSourceContentStore.new(storage_root: storage_root) }
  let(:screen_result) do
    EpisodeArtifactScreenService::Result.new(status: "no_patterns_detected", findings: [], error_code: nil)
  end
  let(:scanner) { double(screen: screen_result) }
  let(:service) do
    described_class.new(
      catalog_store: catalog_store, content_store: content_store, scanner: scanner,
      clock: -> { Time.utc(2026, 11, 18, 12) }
    )
  end

  before do
    expect(content_store.write(
      source: source, text: content, content_sha256: content_sha256, fetched_at: Time.utc(2026, 11, 18, 11)
    )).to be(true)
    allow(PipelineConfigService).to receive_messages(llm_endpoint: "http://127.0.0.1:1234", llm_model: "local-review-model")
  end

  after { FileUtils.remove_entry(storage_root) }

  it "records a loopback decision as automated and binds it to the exact passage hash" do
    chat = instance_double("RubyLLM::Chat")
    response = Struct.new(:content).new(JSON.generate(decision: "clear", reason_code: "no_material_risk"))
    allow(RubyLLM).to receive(:chat).and_return(chat)
    allow(chat).to receive(:with_instructions).and_return(chat)
    expect(chat).to receive(:ask).with(a_string_including(source_id, content)).and_return(response)

    result = service.review(source_id: source_id, expected_content_sha256: content_sha256)

    expect(result).to have_attributes(status: "automated_source_review_clear", content_sha256: content_sha256)
    review = content_store.read(source_id).fetch("review")
    expect(review).to include(
      "status" => "clear", "reviewer_kind" => "automated", "reviewed_by" => "episode_local_content_policy",
      "content_sha256" => content_sha256, "policy_ids" => [described_class::POLICY_ID],
      "provider" => "loopback_local", "model" => "local-review-model", "finding_codes" => ["no_material_risk"]
    )
  end

  it "discards content and skips the model when the deterministic scanner flags the passage" do
    flagged = EpisodeArtifactScreenService::Result.new(
      status: "review_required", findings: [{ "detector" => "sensitive-context" }], error_code: nil
    )
    allow(scanner).to receive(:screen).and_return(flagged)
    expect(RubyLLM).not_to receive(:chat)

    result = service.review(source_id: source_id, expected_content_sha256: content_sha256)

    expect(result.status).to eq("held")
    expect(content_store.read(source_id)).to include("text" => nil)
    expect(content_store.read(source_id).dig("review", "reviewer_kind")).to eq("automated")
  end

  it "holds on an ambiguous local-model response and does not retain the passage" do
    chat = instance_double("RubyLLM::Chat")
    response = Struct.new(:content).new("not json")
    allow(RubyLLM).to receive(:chat).and_return(chat)
    allow(chat).to receive(:with_instructions).and_return(chat)
    allow(chat).to receive(:ask).and_return(response)

    result = service.review(source_id: source_id, expected_content_sha256: content_sha256)

    expect(result.status).to eq("held")
    expect(content_store.read(source_id)).to include("text" => nil)
    expect(content_store.read(source_id).dig("review", "finding_codes")).to eq(["context_unclear"])
  end
end
