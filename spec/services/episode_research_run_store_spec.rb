# frozen_string_literal: true

require "rails_helper"

RSpec.describe EpisodeResearchRunStore do
  let(:temporary_root) { Dir.mktmpdir }
  let(:store) { described_class.new(storage_root: File.join(temporary_root, "research-runs")) }
  let(:run_id) { "episode-run-#{"d" * 32}" }
  let(:question) { "What did these public discussions leave unresolved?" }
  let(:draft) do
    {
      "schema_version" => "1.0", "thesis_options" => ["A hypothesis"], "episode_angles" => [],
      "supported_points" => [], "open_questions" => [], "unsupported_claims_to_avoid" => []
    }
  end
  let(:record) do
    {
      "schema_version" => "1.0", "run_id" => run_id, "status" => "draft_requires_human_review",
      "catalog_snapshot_id" => "catalog-1", "draw_id" => "draw-1", "seed" => "seed-1",
      "filters" => { "kinds" => ["article"], "topics" => [], "exclude_source_ids" => [] }, "limit" => 1,
      "selected_source_ids" => ["source-article-001"], "alternate_source_ids" => [],
      "question" => question, "question_sha256" => Digest::SHA256.hexdigest(question.b),
      "draft" => draft, "result_sha256" => Digest::SHA256.hexdigest(JSON.generate(draft)),
      "provider" => "loopback_local", "model" => "synthetic-model",
      "created_at" => "2026-11-18T13:00:00Z", "review" => nil
    }
  end

  after { FileUtils.remove_entry(temporary_root) }

  it "persists only the query and structured draft without source passage text" do
    expect(store.write(record)).to be(true)
    stored = store.read(run_id)

    expect(stored.fetch("question")).to eq(question)
    expect(stored.fetch("draft")).to eq(draft)
    expect(JSON.generate(stored)).not_to include("source passage")
    path = File.join(temporary_root, "research-runs", "#{run_id}.json")
    expect(File.stat(path).mode & 0o777).to eq(0o600)
    expect(File.stat(File.dirname(path)).mode & 0o777).to eq(0o700)
  end

  it "binds development selection to the exact result hash" do
    store.write(record)

    expect(store.review(run_id: run_id, expected_result_sha256: "0" * 64, decision: "develop")).to be(false)
    expect(store.review(run_id: run_id, expected_result_sha256: record.fetch("result_sha256"), decision: "develop")).to be(true)
    expect(store.read(run_id).dig("review", "status")).to eq("selected_for_fact_check")
  end

  it "removes the question and draft when a human holds the candidate" do
    store.write(record)
    expect(store.review(run_id: run_id, expected_result_sha256: record.fetch("result_sha256"), decision: "hold")).to be(true)

    held = store.read(run_id)
    expect(held["question"]).to be_nil
    expect(held["draft"]).to be_nil
    expect(held.dig("review", "status")).to eq("held")
    expect(held.fetch("question_sha256")).to eq(record.fetch("question_sha256"))
  end

  it "records an automated structural selection without calling it human review" do
    candidate_draft = draft.merge(
      "episode_angles" => [{ "title" => "A grounded angle", "source_ids" => ["source-article-001"] }],
      "supported_points" => [{ "text" => "A point", "source_ids" => ["source-article-001"], "locator" => "passage:1" }]
    )
    candidate = record.merge(
      "source_review_policy_id" => EpisodeSourceContentStore::AUTOMATED_REVIEW_POLICY_ID,
      "draft" => candidate_draft,
      "result_sha256" => Digest::SHA256.hexdigest(JSON.generate(candidate_draft))
    )
    expect(store.write(candidate)).to be(true)

    expect(store.automated_select_for_fact_check(
      run_id: run_id,
      expected_result_sha256: candidate.fetch("result_sha256"),
      policy_id: described_class::AUTOMATED_SELECTION_POLICY_ID
    )).to be(true)

    review = store.read(run_id).fetch("review")
    expect(review).to include("status" => "selected_for_fact_check", "reviewer_kind" => "automated",
      "policy_id" => described_class::AUTOMATED_SELECTION_POLICY_ID)
    expect(review).not_to include("reviewer_kind" => "human")
  end

  it "does not automatically select candidates without the source policy or exact result hash" do
    store.write(record)

    expect(store.automated_select_for_fact_check(
      run_id: run_id, expected_result_sha256: record.fetch("result_sha256"),
      policy_id: described_class::AUTOMATED_SELECTION_POLICY_ID
    )).to be(false)
  end

  it "rejects invalid run IDs and modified draft hashes" do
    expect(store.read("../escape")).to be_nil
    expect(store.write(record.merge("result_sha256" => "0" * 64))).to be(false)
  end
end
