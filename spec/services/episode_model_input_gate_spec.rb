# frozen_string_literal: true

require "digest"
require "tmpdir"
require_relative "../../app/services/episode_model_input_gate"

RSpec.describe EpisodeModelInputGate do
  around do |example|
    Dir.mktmpdir("episode-model-input-gate") do |directory|
      @scanner_path = File.join(directory, "audit_public_surface.rb")
      File.write(@scanner_path, "# synthetic scanner\n")
      example.run
    end
  end

  let(:content) { "Synthetic public source text" }
  let(:source) do
    {
      "source_id" => "source-interview-001",
      "kind" => "interview",
      "canonical_url" => "https://www.just3ws.com/interviews/example/",
      "visibility" => "public",
      "rights" => "cleared",
      "consent" => "confirmed",
      "source_screen" => {
        "status" => "clear", "reviewer_id" => "reviewer-1", "reviewer_kind" => "human",
        "reviewed_at" => "2026-11-18T12:00:00Z", "policy_ids" => ["public-source-v1"],
        "content_sha256" => Digest::SHA256.hexdigest(content.b)
      }
    }
  end
  let(:source_catalog) do
    {
      "schema_version" => "1.0",
      "snapshot_id" => "catalog-test-001",
      "refreshed_at" => "2026-11-18T12:00:00Z",
      "sources" => [source.slice("source_id", "kind", "canonical_url", "visibility", "rights", "consent").merge(
        "eligibility" => "approved", "approved_by" => "reviewer-1", "approved_at" => "2026-11-18T12:00:00Z",
        "approval_policy_ids" => ["public-source-v1"]
      )]
    }
  end
  let(:human_review) do
    {
      "source_id" => source.fetch("source_id"),
      "status" => "clear",
      "reviewer_kind" => "human",
      "reviewed_at" => "2026-11-18T12:01:00Z",
      "policy_ids" => ["public-source-v1"],
      "content_sha256" => Digest::SHA256.hexdigest(content.b)
    }
  end

  it "yields exact screened content only after public rights and hash-bound human review pass" do
    process = instance_double(Process::Status, exitstatus: 0)
    allow(Open3).to receive(:capture3).and_return([JSON.generate(status: "no_patterns_detected", findings: []), "", process])
    yielded_content = nil

    result = described_class.with_model_input(
      source: source,
      source_catalog: source_catalog,
      human_review: human_review,
      content: content,
      scanner_path: @scanner_path
    ) { |safe_content| yielded_content = safe_content }

    expect(result.status).to eq("ready_for_model_input")
    expect(result.privacy_clearance?).to be(false)
    expect(yielded_content).to eq(content)
  end

  it "holds content when the human review is bound to different text" do
    expect(Open3).not_to receive(:capture3)
    yielded = false

    result = described_class.with_model_input(
      source: source,
      source_catalog: source_catalog,
      human_review: human_review.merge("content_sha256" => "0" * 64),
      content: content,
      scanner_path: @scanner_path
    ) { yielded = true }

    expect(result.error_code).to eq("human_source_review_required")
    expect(yielded).to be(false)
  end

  it "accepts exact-hash automated review only under the named series policy" do
    policy_id = EpisodeSourceContentStore::AUTOMATED_REVIEW_POLICY_ID
    content_sha256 = Digest::SHA256.hexdigest(content.b)
    automated_source = source.merge("source_screen" => {
      "status" => "clear", "reviewer_id" => "episode_local_content_policy", "reviewer_kind" => "automated",
      "reviewed_at" => "2026-11-18T12:00:00Z", "policy_ids" => [policy_id], "content_sha256" => content_sha256
    })
    automated_review = {
      "source_id" => source.fetch("source_id"), "status" => "clear", "reviewer_id" => "episode_local_content_policy",
      "reviewer_kind" => "automated", "reviewed_at" => "2026-11-18T12:00:00Z", "policy_ids" => [policy_id],
      "provider" => "loopback_local", "model" => "local-review-model",
      "finding_codes" => ["no_material_risk"], "content_sha256" => content_sha256
    }
    process = instance_double(Process::Status, exitstatus: 0)
    allow(Open3).to receive(:capture3).and_return([JSON.generate(status: "no_patterns_detected", findings: []), "", process])

    accepted = described_class.with_model_input(
      source: automated_source, source_catalog: source_catalog, human_review: nil,
      automated_review: automated_review, automation_policy_id: policy_id, content: content,
      scanner_path: @scanner_path
    ) { |safe_content| expect(safe_content).to eq(content) }
    rejected = described_class.with_model_input(
      source: automated_source, source_catalog: source_catalog, human_review: nil,
      automated_review: automated_review, automation_policy_id: nil, content: content,
      scanner_path: @scanner_path
    ) { }

    expect(accepted.status).to eq("ready_for_model_input")
    expect(rejected.error_code).to eq("human_source_review_required")
  end

  it "holds and exposes detector codes without yielding matched content" do
    process = instance_double(Process::Status, exitstatus: 2)
    response = JSON.generate(status: "review_required", findings: [{ detector: "credential-assignment", category: "credential", risk: "critical" }])
    allow(Open3).to receive(:capture3).and_return([response, "", process])
    yielded = false

    result = described_class.with_model_input(
      source: source,
      source_catalog: source_catalog,
      human_review: human_review,
      content: content,
      scanner_path: @scanner_path
    ) { yielded = true }

    expect(result.status).to eq("held")
    expect(result.finding_codes).to eq(["credential-assignment"])
    expect(yielded).to be(false)
    expect(result.to_h.values).not_to include(content)
  end

  it "fails closed for unapproved catalog sources" do
    candidate_catalog = Marshal.load(Marshal.dump(source_catalog))
    candidate_catalog.fetch("sources").first["eligibility"] = "candidate"

    result = described_class.with_model_input(
      source: source,
      source_catalog: candidate_catalog,
      human_review: human_review,
      content: content,
      scanner_path: @scanner_path
    ) { raise "must not yield" }

    expect(result.error_code).to eq("source_not_catalog_approved")
  end

  it "rejects a private package source even when its catalog record is public" do
    private_source = source.merge("visibility" => "private")

    result = described_class.with_model_input(
      source: private_source,
      source_catalog: source_catalog,
      human_review: human_review,
      content: content,
      scanner_path: @scanner_path
    ) { raise "must not yield" }

    expect(result.error_code).to eq("source_not_catalog_approved")
  end
end
