# frozen_string_literal: true

require "rails_helper"

RSpec.describe EpisodeClaimEvidenceVerificationService do
  let(:source_id) { "source-#{"a" * 64}" }
  let(:content) { "Passage 1:\nThe speakers will be real software developers. Not cardboard cutouts." }
  let(:content_sha256) { Digest::SHA256.hexdigest(content.b) }
  let(:locator) { "passage:1@sha256:#{content_sha256}" }
  let(:source) do
    {
      "source_id" => source_id, "kind" => "article", "canonical_url" => "https://www.just3ws.com/2020/01/02/example/",
      "visibility" => "public", "eligibility" => "approved", "rights" => "cleared", "consent" => "not_applicable"
    }
  end
  let(:catalog) { { "snapshot_id" => "catalog-1", "sources" => [source] } }
  let(:source_input) do
    {
      "source" => source.merge(
        "evidence_locators" => [locator],
        "source_screen" => {
          "status" => "clear", "reviewer_kind" => "automated", "content_sha256" => content_sha256,
          "policy_ids" => [EpisodeAutomatedSourceReviewService::POLICY_ID]
        }
      ),
      "content" => content,
      "automated_review" => {
        "status" => "clear", "reviewer_kind" => "automated", "content_sha256" => content_sha256,
        "policy_ids" => [EpisodeAutomatedSourceReviewService::POLICY_ID]
      }
    }
  end
  let(:disclosure) { "This is an AI-created interpretation." }
  let(:artifact_content) { "Source quote: The speakers will be real software developers. Not cardboard cutouts. #{disclosure}" }
  let(:package) do
    {
      "episode_id" => "episode-#{"b" * 24}",
      "series" => { "slug" => "ramblin-aimblin" },
      "query" => { "corpus_snapshot" => "catalog-1" },
      "sources" => [source.merge(
        "source_screen" => {
          "status" => "clear", "reviewer_kind" => "automated", "content_sha256" => content_sha256,
          "policy_ids" => [EpisodeAutomatedSourceReviewService::POLICY_ID]
        }
      )],
      "artifacts" => %w[article episode_script].map do |kind|
        { "kind" => kind, "content" => artifact_content, "sha256" => Digest::SHA256.hexdigest(artifact_content.b) }
      end,
      "release" => { "ai_disclosure" => disclosure },
      "claims" => [
        {
          "claim_id" => "claim-001", "kind" => "source_fact",
          "text" => "The speakers will be real software developers. Not cardboard cutouts.",
          "evidence" => [{ "source_id" => source_id, "locator" => locator }], "verification" => "unverified"
        }
      ]
    }
  end

  it "clears only a verbatim factual claim bound to current reviewed evidence" do
    result = described_class.new.verify(package: package, source_catalog: catalog, source_inputs: [source_input])

    expect(result).to have_attributes(
      status: "automated_claim_evidence_clear", verified_claim_ids: ["claim-001"], error_codes: []
    )
    expect(result.evidence_sha256).to match(/\A[a-f0-9]{64}\z/)
  end

  it "holds paraphrases rather than treating lexical similarity as proof" do
    package["claims"][0]["text"] = "The post promotes authentic speakers."

    result = described_class.new.verify(package: package, source_catalog: catalog, source_inputs: [source_input])

    expect(result.status).to eq("held")
    expect(result.error_codes).to include("claim_not_verbatim_in_evidence")
  end

  it "matches verbatim GitHub text after removing locator line wrappers and HTML tags" do
    commit = "d" * 40
    code_content = "L7: <strong>Big announcement for today? .NET Rocks! will be broadcasting LIVE\nL8: from the Chicago Code Camp!</strong>"
    code_sha256 = Digest::SHA256.hexdigest(code_content.b)
    code_locator = "lines:7-8@commit:#{commit}@sha256:#{code_sha256}"
    code_source = source.merge(
      "kind" => "github_file",
      "canonical_url" => "https://github.com/just3ws/example/blob/#{commit}/event.html#L7-L8",
      "evidence_locators" => [code_locator],
      "source_screen" => {
        "status" => "clear", "reviewer_kind" => "automated", "content_sha256" => code_sha256,
        "policy_ids" => [EpisodeAutomatedSourceReviewService::POLICY_ID]
      }
    )
    code_catalog = catalog.merge("sources" => [code_source.except("evidence_locators", "source_screen")])
    code_input = {
      "source" => code_source,
      "content" => code_content,
      "automated_review" => {
        "status" => "clear", "reviewer_kind" => "automated", "content_sha256" => code_sha256,
        "policy_ids" => [EpisodeAutomatedSourceReviewService::POLICY_ID]
      }
    }
    code_package = package.deep_dup
    code_package["sources"] = [code_source]
    code_package["claims"][0]["text"] = "Big announcement for today? .NET Rocks! will be broadcasting LIVE from the Chicago Code Camp!"
    code_package["claims"][0]["evidence"][0]["locator"] = code_locator
    code_package["artifacts"].each do |artifact|
      artifact["content"] = "#{code_package.dig("claims", 0, "text")} #{disclosure}"
      artifact["sha256"] = Digest::SHA256.hexdigest(artifact["content"].b)
    end

    result = described_class.new.verify(package: code_package, source_catalog: code_catalog, source_inputs: [code_input])

    expect(result).to have_attributes(status: "automated_claim_evidence_clear", verified_claim_ids: ["claim-001"])
  end

  it "requires the exact verified quote to appear in both public artifacts" do
    package["artifacts"][1]["content"] = "A paraphrased script with a claim ID. #{disclosure}"
    package["artifacts"][1]["sha256"] = Digest::SHA256.hexdigest(package["artifacts"][1]["content"].b)

    result = described_class.new.verify(package: package, source_catalog: catalog, source_inputs: [source_input])

    expect(result.error_codes).to include("claim_not_verbatim_in_artifacts")
  end

  it "holds evidence from an unreviewed or hash-mismatched source" do
    source_input["source"]["source_screen"]["content_sha256"] = "c" * 64

    result = described_class.new.verify(package: package, source_catalog: catalog, source_inputs: [source_input])

    expect(result.error_codes).to include("source_content_not_reviewed")
    expect(result.verified_claim_ids).to be_empty
  end

  it "holds when package source identity differs from the approved catalog" do
    package["sources"][0] = package["sources"][0].merge("canonical_url" => "https://www.just3ws.com/2020/01/02/other/")

    result = described_class.new.verify(package: package, source_catalog: catalog, source_inputs: [source_input])

    expect(result.error_codes).to include("source_catalog_mismatch")
  end

  it "holds when any cited locator is absent from the reviewed source" do
    package["claims"][0]["evidence"][0]["locator"] = "passage:2@sha256:#{content_sha256}"

    result = described_class.new.verify(package: package, source_catalog: catalog, source_inputs: [source_input])

    expect(result.error_codes).to include("claim_evidence_locator_invalid")
  end

  it "accepts interpretations only when they are excluded from factual verification" do
    package["claims"][0]["kind"] = "interpretation"
    package["claims"][0]["verification"] = "not_applicable"

    result = described_class.new.verify(package: package, source_catalog: catalog, source_inputs: [source_input])

    expect(result).to have_attributes(status: "automated_claim_evidence_clear", verified_claim_ids: [], error_codes: [])
  end

  it "fails closed for other series and stale catalog snapshots" do
    package["series"]["slug"] = "another-series"
    package["query"]["corpus_snapshot"] = "catalog-old"

    result = described_class.new.verify(package: package, source_catalog: catalog, source_inputs: [source_input])

    expect(result.error_codes).to contain_exactly("catalog_snapshot_changed", "wrong_series")
  end

  it "accepts author_claim and claims with what_would_verify without requiring verbatim evidence matching" do
    package["claims"][0]["kind"] = "author_claim"
    package["claims"][0]["text"] = "Nondeterministic systems reward small, verifiable seams."
    package["claims"][0]["what_would_verify"] = "Compare defect rates across two release cycles."

    result = described_class.new.verify(package: package, source_catalog: catalog, source_inputs: [source_input])

    expect(result).to have_attributes(status: "automated_claim_evidence_clear", verified_claim_ids: ["claim-001"], error_codes: [])
  end
end
