# frozen_string_literal: true

require "rails_helper"

RSpec.describe EpisodeWorkbenchService do
  before do
    allow(EpisodeLlmProvider).to receive_messages(provider_label: "loopback_local", model_label: "llama-3.1-8b")
  end

  let(:source_id) { "source-#{"c" * 64}" }
  let(:source) do
    {
      "source_id" => source_id, "kind" => "article",
      "canonical_url" => "https://www.just3ws.com/2020/01/02/example/",
      "visibility" => "public", "eligibility" => "approved", "rights" => "cleared", "consent" => "not_applicable",
      "approved_by" => "local_operator", "approved_at" => "2026-11-18T12:00:00Z", "approval_policy_ids" => ["public-source-review-v1"]
    }
  end
  let(:catalog) do
    { "schema_version" => "1.0", "snapshot_id" => "catalog-workbench-1", "refreshed_at" => "2026-11-18T12:00:00Z", "sources" => [source] }
  end
  let(:draw) do
    EpisodeSourceDrawService::Result.new(
      status: "draw_ready", draw_id: "draw-abc123", snapshot_id: catalog.fetch("snapshot_id"),
      seed: "seed-1", filters: { "kinds" => ["article"], "topics" => [], "exclude_source_ids" => [] },
      limit: 1, ranked_source_ids: [source_id], selected_sources: [source], alternates: [], error_code: nil
    )
  end
  let(:model_source) do
    {
      "source" => source.merge("locator" => { "type" => "public_record", "value" => source.fetch("canonical_url") }),
      "human_review" => { "source_id" => source_id, "status" => "clear", "reviewer_kind" => "human" },
      "content" => "Synthetic reviewed source passage"
    }
  end
  let(:draft) do
    {
      "schema_version" => "1.0", "thesis_options" => ["A supported hypothesis"],
      "episode_angles" => [{ "title" => "A careful title", "premise" => "A supported premise", "source_ids" => [source_id] }],
      "supported_points" => [{ "text" => "A source-grounded point", "kind" => "source_fact", "source_ids" => [source_id], "locator" => source.fetch("canonical_url") }],
      "open_questions" => [], "unsupported_claims_to_avoid" => []
    }
  end
  let(:catalog_store) { double(read: catalog) }
  let(:draw_service) { double }
  let(:content_service) { double }
  let(:provider) { double }
  let(:run_store) { double }
  let(:service) do
    described_class.new(
      catalog_store: catalog_store, content_service: content_service, draw_service: draw_service,
      provider: provider, run_store: run_store, clock: -> { Time.utc(2026, 11, 18, 13) }
    )
  end

  it "does not call the provider when there are no eligible sources" do
    no_sources = EpisodeSourceDrawService::Result.new(
      status: "no_eligible_sources", draw_id: "draw-empty", snapshot_id: catalog.fetch("snapshot_id"), seed: "seed-1",
      filters: {}, limit: 1, ranked_source_ids: [], selected_sources: [], alternates: [], error_code: nil
    )
    allow(draw_service).to receive(:draw).and_return(no_sources)
    expect(provider).not_to receive(:propose)
    expect(run_store).not_to receive(:write)

    result = service.run(question: "What pattern remains unfinished?", seed: "seed-1", filters: {}, limit: 1)
    expect(result.error_code).to eq("no_eligible_sources")
  end

  it "requires every drawn source to have exact-hash human review before provider use" do
    allow(draw_service).to receive(:draw).and_return(draw)
    allow(content_service).to receive(:model_input_record).with(source_id: source_id, catalog: catalog).and_return(nil)
    expect(provider).not_to receive(:propose)
    expect(run_store).not_to receive(:write)

    result = service.run(question: "What pattern remains unfinished?", seed: "seed-1", filters: {}, limit: 1)
    expect(result.error_code).to eq("source_content_review_required")
  end

  it "stops if the source catalog changes after records are prepared" do
    changed_catalog = catalog.merge("snapshot_id" => "catalog-workbench-2")
    allow(catalog_store).to receive(:read).and_return(catalog, changed_catalog)
    allow(draw_service).to receive(:draw).and_return(draw)
    allow(content_service).to receive(:model_input_record).and_return(model_source)
    expect(provider).not_to receive(:propose)

    result = service.run(question: "What pattern remains unfinished?", seed: "seed-1", filters: {}, limit: 1)
    expect(result.error_code).to eq("catalog_changed_before_provider")
  end

  it "passes reviewed hash-bound sources through the provider and stores a private review candidate" do
    allow(draw_service).to receive(:draw).and_return(draw)
    allow(content_service).to receive(:model_input_record).and_return(model_source)
    allow(provider).to receive(:propose).and_return(EpisodeResearchProvider::Result.new(
      status: "draft_requires_human_review", draft: draft, source_ids: [source_id], error_code: nil, finding_codes: []
    ))
    expect(run_store).to receive(:write) do |record|
      expect(record.fetch("question")).to eq("What pattern remains unfinished?")
      expect(record.fetch("selected_source_ids")).to eq([source_id])
      expect(record.fetch("alternate_source_ids")).to eq([])
      expect(record.fetch("draft")).to eq(draft)
      expect(record.fetch("provider")).to eq("loopback_local")
      expect(record.fetch("model")).to eq("llama-3.1-8b")
      expect(JSON.generate(record)).not_to include("Synthetic reviewed source passage")
      true
    end

    result = service.run(question: "What pattern remains unfinished?", seed: "seed-1", filters: {}, limit: 1)
    expect(result).to have_attributes(status: "draft_requires_human_review", candidate_ready?: true)
    expect(result.run_id).to match(/\Aepisode-run-[a-f0-9]{32}\z/)
  end

  it "does not store a provider-held candidate" do
    allow(draw_service).to receive(:draw).and_return(draw)
    allow(content_service).to receive(:model_input_record).and_return(model_source)
    allow(provider).to receive(:propose).and_return(EpisodeResearchProvider::Result.new(
      status: "held", draft: nil, source_ids: [source_id], error_code: "generated_artifact_screen_review_required",
      finding_codes: ["private-context-marker"]
    ))
    expect(run_store).not_to receive(:write)

    result = service.run(question: "What pattern remains unfinished?", seed: "seed-1", filters: {}, limit: 1)
    expect(result.error_code).to eq("generated_artifact_screen_review_required")
    expect(result.finding_codes).to eq(["private-context-marker"])
  end

  it "permits separately reviewed GitHub file content but rejects repository metadata as research text" do
    github_file = source.merge(
      "kind" => "github_file", "canonical_url" => "https://github.com/just3ws/example/blob/#{"d" * 40}/lib/example.rb#L1-L4",
      "parent_source_id" => "source-#{"e" * 64}", "content_revision" => "d" * 40,
      "locator" => { "type" => "commit_file_lines", "value" => "https://github.com/just3ws/example/blob/#{"d" * 40}/lib/example.rb#L1-L4" },
      "evidence_locators" => ["lines:1-4@commit:#{"d" * 40}@sha256:#{"f" * 64}"]
    )
    github_draw = draw.with(selected_sources: [github_file], ranked_source_ids: [github_file.fetch("source_id")])
    allow(draw_service).to receive(:draw).and_return(github_draw)
    allow(content_service).to receive(:model_input_record).with(source_id: source_id, catalog: catalog).and_return(nil)
    expect(provider).not_to receive(:propose)

    result = service.run(question: "What project thread matters?", seed: "seed-1", filters: { "kinds" => ["github_file"] })
    expect(result.error_code).to eq("source_content_review_required")

    unsupported = service.run(question: "What project thread matters?", seed: "seed-1", filters: { "kinds" => ["github_repository"] })
    expect(unsupported.error_code).to eq("source_kind_not_retrievable")
  end
end
