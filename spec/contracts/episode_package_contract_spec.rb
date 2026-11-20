# frozen_string_literal: true

require_relative "../../app/services/episode_package_contract"
require "digest"

RSpec.describe EpisodePackageContract do
  let(:package) { candidate_package }
  let(:source_catalog) do
    {
      "schema_version" => "1.0",
      "snapshot_id" => package.dig("query", "corpus_snapshot"),
      "refreshed_at" => "2026-11-18T12:00:00Z",
      "sources" => package.fetch("sources").map do |source|
        source.slice("source_id", "kind", "canonical_url", "visibility", "rights", "consent")
          .merge("eligibility" => "approved", "screening" => source.dig("source_screen", "status"),
            "approved_by" => "reviewer-1", "approved_at" => "2026-11-18T12:00:00Z",
            "approval_policy_ids" => ["public-series-v1"])
      end
    }
  end

  it "accepts a structurally valid candidate without treating it as release approved" do
    expect(described_class.validate(package)).to be_valid
    expect(described_class.validate(package, release_ready: true, source_catalog: source_catalog).error_codes)
      .to include("release_not_approved")
  end

  it "preserves automated source-risk review provenance on a private candidate" do
    package["sources"][0]["source_screen"] = {
      "status" => "clear", "reviewer_id" => "episode_local_content_policy", "reviewer_kind" => "automated",
      "reviewed_at" => "2026-11-19T12:00:00Z", "content_sha256" => "c" * 64,
      "policy_ids" => ["ramblin-aimblin-source-review-v1"]
    }

    expect(described_class.validate(package)).to be_valid
  end

  it "requires every public-facing review gate before release-ready validation" do
    package["release"]["status"] = "approved"

    result = described_class.validate(package, release_ready: true, source_catalog: source_catalog)

    expect(result).not_to be_valid
    expect(result.error_codes).to include("const", "enum")
  end

  it "accepts an approved package after synthetic review gates are cleared" do
    clear_review_gates(package)
    package["release"]["status"] = "approved"

    expect(described_class.validate(package, release_ready: true, source_catalog: source_catalog)).to be_valid
  end

  it "requires independent human verification for factual claims at release time" do
    clear_review_gates(package)
    package["release"]["status"] = "approved"
    package["claims"][0]["verification"] = "unverified"
    package["claims"][0].delete("verification_review")

    expect(described_class.validate(package, release_ready: true, source_catalog: source_catalog).error_codes)
      .to include("enum")

    clear_review_gates(package)
    package["release"]["status"] = "approved"
    package["claims"][0]["verification_review"]["reviewer_kind"] = "local_rule"
    expect(described_class.validate(package, release_ready: true, source_catalog: source_catalog).error_codes)
      .to include("enum")
  end

  it "accepts automated release reviews only under the Ramblin policy set" do
    clear_review_gates(package)
    package["release"]["status"] = "approved"
    package["claims"][0]["verification_review"].merge!(
      "reviewer_kind" => "automated",
      "policy_ids" => [EpisodePackageContract::CLAIM_VERIFICATION_POLICY_ID],
      "evidence_sha256" => "a" * 64
    )
    package["reviews"]["privacy"].merge!(
      "reviewer_kind" => "automated", "policy_ids" => [EpisodePackageContract::ARTIFACT_REVIEW_POLICY_ID]
    )
    package["reviews"]["rights"].merge!(
      "reviewer_kind" => "automated", "policy_ids" => ["ramblin-aimblin-rights-v1"]
    )
    package["reviews"]["editorial"].merge!(
      "reviewer_kind" => "automated", "policy_ids" => ["ramblin-aimblin-editorial-v1"]
    )
    package["artifacts"].each do |artifact|
      artifact["screen"].merge!(
        "reviewer_kind" => "automated",
        "policy_ids" => [EpisodePackageContract::ARTIFACT_REVIEW_POLICY_ID],
        "content_sha256" => artifact.fetch("sha256")
      )
    end

    result = described_class.validate(
      package, release_ready: true, source_catalog: source_catalog, automated_release: true
    )

    expect(result).to be_valid
  end

  it "does not accept automated release review for another target" do
    clear_review_gates(package)
    package["release"]["status"] = "approved"
    package["series"]["slug"] = "another-series"

    result = described_class.validate(package, release_ready: true, source_catalog: source_catalog, automated_release: true)

    expect(result.error_codes).to include("const")
  end

  it "does not let factual claim kinds use not_applicable verification at release" do
    clear_review_gates(package)
    package["release"]["status"] = "approved"
    package["claims"][0]["verification"] = "not_applicable"
    package["claims"][0].delete("verification_review")

    expect(described_class.validate(package, release_ready: true, source_catalog: source_catalog).error_codes)
      .to eq(["claim_unverified"])
  end

  it "rejects non-public sources and unresolved rights in approved packages" do
    clear_review_gates(package)
    package["release"]["status"] = "approved"
    package["sources"][0]["visibility"] = "unlisted"
    package["sources"][0]["rights"] = "pending"

    result = described_class.validate(package, release_ready: true, source_catalog: source_catalog)

    expect(result).not_to be_valid
    expect(result.error_codes).to include("const", "enum")
  end

  it "rejects claims that refer to undeclared source IDs without echoing claim text" do
    package["claims"][0]["text"] = "PRIVATE_MARKER_DO_NOT_ECHO"
    package["claims"][0]["evidence"][0]["source_id"] = "missing-source"

    result = described_class.validate(package)

    expect(result.error_codes).to include("unknown_evidence_source")
    expect(result.error_codes.join).not_to include("PRIVATE_MARKER_DO_NOT_ECHO")
  end

  it "rejects evidence locators that do not belong to the reviewed source revision" do
    package["sources"][0]["evidence_locators"] = ["passage:1@sha256:#{"c" * 64}"]
    package["claims"][0]["evidence"][0]["locator"] = "passage:2@sha256:#{"c" * 64}"
    replace_artifact_citations("passage:2@sha256:#{"c" * 64}")

    expect(described_class.validate(package).error_codes).to include("invalid_evidence_locator")
  end

  it "accepts passage citations bound to the source content hash" do
    locator = "passage:1@sha256:#{"c" * 64}"
    package["sources"][0]["evidence_locators"] = [locator]
    package["claims"][0]["evidence"][0]["locator"] = locator
    replace_artifact_citations(locator)

    expect(described_class.validate(package)).to be_valid
  end

  it "rejects article or script content whose recorded SHA-256 does not match" do
    package.fetch("artifacts").first["content"] = "Changed after screening [Claim: claim-001]."

    expect(described_class.validate(package).error_codes).to include("artifact_content_hash_mismatch")
  end

  it "requires every claim ledger ID to appear in both the article and episode script" do
    package.fetch("artifacts").last["content"] = "Script without the ledger reference."
    package.fetch("artifacts").last["sha256"] = Digest::SHA256.hexdigest(package.fetch("artifacts").last.fetch("content").b)

    expect(described_class.validate(package).error_codes).to include("artifact_claim_reference_missing")
  end

  it "requires each artifact claim to retain its public URL and passage locator" do
    artifact = package.fetch("artifacts").first
    artifact["content"] = "Claim reference only [Claim: claim-001]."
    artifact["sha256"] = Digest::SHA256.hexdigest(artifact.fetch("content").b)

    expect(described_class.validate(package).error_codes).to include("artifact_claim_reference_missing")
  end

  it "requires the disclosure in both paired artifacts" do
    artifact = package.fetch("artifacts").first
    artifact["content"] = "Article without disclosure [Claim: claim-001]. Source https://example.org/article at Synthetic section."
    artifact["sha256"] = Digest::SHA256.hexdigest(artifact.fetch("content").b)

    expect(described_class.validate(package).error_codes).to include("artifact_disclosure_missing")
  end

  it "requires storyboard assets and TMI dispositions to point to declared sources" do
    package["storyboard"][0]["asset_source_id"] = "missing-source"
    package["reviews"]["privacy"]["tmi_dispositions"] = [
      { "source_id" => "missing-source", "decision" => "generalize" }
    ]

    expect(described_class.validate(package).error_codes).to eq(["unknown_source_reference"])
  end

  it "rejects duplicate source IDs that could make evidence attribution ambiguous" do
    package["sources"] << package["sources"][0].dup

    expect(described_class.validate(package).error_codes).to eq(["duplicate_source_id"])
  end

  it "requires confirmed consent for interview and public-video sources at release time" do
    clear_review_gates(package)
    package["release"]["status"] = "approved"
    package["sources"][0]["kind"] = "interview"
    package["storyboard"][0]["consent"] = "not_applicable"
    catalog = source_catalog
    catalog["sources"][0]["consent"] = "confirmed"

    expect(described_class.validate(package, release_ready: true, source_catalog: catalog).error_codes)
      .to contain_exactly("interview_consent_required", "source_catalog_mismatch", "storyboard_consent_required")
  end

  it "requires each package source to match an approved catalog ID and URL" do
    clear_review_gates(package)
    package["release"]["status"] = "approved"
    source_catalog["sources"][0]["canonical_url"] = "https://example.org/different"

    expect(described_class.validate(package, release_ready: true, source_catalog: source_catalog).error_codes)
      .to eq(["source_catalog_mismatch"])
  end

  it "fails closed on duplicate catalog IDs" do
    clear_review_gates(package)
    package["release"]["status"] = "approved"
    source_catalog["sources"] << source_catalog["sources"][0].dup

    expect(described_class.validate(package, release_ready: true, source_catalog: source_catalog).error_codes)
      .to eq(["source_catalog_duplicate_id"])
  end

  it "rejects sources absent from the catalog and catalog entries not approved as public" do
    clear_review_gates(package)
    package["release"]["status"] = "approved"
    catalog = source_catalog
    package["sources"][0]["source_id"] = "source-002"
    package["claims"][0]["evidence"][0]["source_id"] = "source-002"
    package["storyboard"][0]["asset_source_id"] = "source-002"
    expect(described_class.validate(package, release_ready: true, source_catalog: catalog).error_codes)
      .to eq(["source_not_in_catalog"])

    package["sources"][0]["source_id"] = "source-001"
    package["claims"][0]["evidence"][0]["source_id"] = "source-001"
    package["storyboard"][0]["asset_source_id"] = "source-001"
    catalog["sources"][0]["eligibility"] = "candidate"
    expect(described_class.validate(package, release_ready: true, source_catalog: catalog).error_codes)
      .to eq(["source_not_approved"])
  end

  it "fails release-ready validation when the catalog is missing or malformed" do
    clear_review_gates(package)
    package["release"]["status"] = "approved"

    expect(described_class.validate(package, release_ready: true).error_codes).to eq(["source_catalog_unavailable"])
    expect(described_class.validate(package, release_ready: true, source_catalog: { "sources" => [] }).error_codes)
      .to eq(["source_catalog_unavailable"])
  end

  it "rejects voice cloning and AI depictions of real people" do
    package["storyboard"][0]["voice_clone"] = true
    package["storyboard"][0]["ai_depiction_of_real_person"] = true

    expect(described_class.validate(package).valid?).to be(false)
  end

  it "requires storyboard beats to state what viewers see, hear, and why it is relevant" do
    package["storyboard"][0].delete("what_viewers_hear")

    expect(described_class.validate(package).valid?).to be(false)
  end

  it "requires time ranges for recorded sound even when the visual is an original graphic" do
    beat = package.fetch("storyboard").first
    beat["voice_treatment"] = "source_recording"
    beat["visual_treatment"] = "original_graphic"
    beat.delete("start_time_seconds")
    beat.delete("end_time_seconds")

    expect(described_class.validate(package).valid?).to be(false)
  end

  it "requires time ranges for source footage storyboard beats" do
    package["storyboard"][0]["visual_treatment"] = "source_footage"

    expect(described_class.validate(package).valid?).to be(false)
  end

  it "returns generic safe errors for malformed input and unexpected schema details" do
    expect(described_class.validate("{").error_codes).to eq(["invalid_json"])
    expect(described_class.validate("x" * (described_class::MAX_PACKAGE_BYTES + 1)).error_codes)
      .to eq(["input_too_large"])
  end

  def candidate_package
    review = {
      "status" => "pending", "reviewer_id" => "reviewer-1", "reviewer_kind" => "human",
      "reviewed_at" => "2026-11-18T12:00:00Z", "policy_ids" => ["public-series-v1"]
    }
    {
      "schema_version" => "1.0", "episode_id" => "synthetic-example-001",
      "series" => { "slug" => "ramblin-aimblin", "playlist_id" => "PLBL0frEzrqqQ", "watermark" => {
        "required" => true, "series_name" => "Ramblin' & AImblin'", "perspective" => "AI perspective",
        "owner_name" => "Mike Hall", "owner_email" => "mike@just3ws.com", "owner_handle" => "just3ws"
      } },
      "query" => { "text" => "A synthetic topic", "seed" => "seed-1", "corpus_snapshot" => "snapshot-1", "screen" => review.dup },
      "sources" => [{
        "source_id" => "source-001", "kind" => "article", "canonical_url" => "https://example.org/article",
        "visibility" => "public", "rights" => "pending", "consent" => "not_applicable",
        "locator" => { "type" => "article_section", "value" => "Synthetic section" }, "source_screen" => review.dup
      }],
      "claims" => [{
        "claim_id" => "claim-001", "text" => "Synthetic claim", "kind" => "source_fact",
        "evidence" => [{ "source_id" => "source-001", "locator" => "Synthetic section" }], "verification" => "unverified"
      }],
      "storyboard" => [{
        "beat_id" => "beat-001", "asset_source_id" => "source-001", "locator" => "Synthetic section",
        "purpose" => "Establish an example", "visual_treatment" => "original_graphic",
        "what_viewers_see" => "An original citation card displays a locator.",
        "what_viewers_hear" => "Planned human narration, recording not made.",
        "story_relevance" => "Connects the claim to its cited source.",
        "rights" => "pending", "consent" => "not_applicable",
        "source_context" => "needs_review", "voice_treatment" => "new_human_narration",
        "voice_clone" => false, "ai_depiction_of_real_person" => false
      }],
      "artifacts" => %w[article episode_script].map do |kind|
        content = "Synthetic #{kind} content [Claim: claim-001]. Source https://example.org/article at Synthetic section. Synthetic example disclosure."
        { "artifact_id" => "artifact-#{kind}", "kind" => kind, "sha256" => Digest::SHA256.hexdigest(content.b),
          "screen" => review.dup, "automated_screen" => review.merge("reviewer_kind" => "local_rule").dup,
          "content" => content }
      end,
      "provenance" => { "provider" => "loopback_local", "model" => "synthetic-model", "created_at" => "2026-11-18T12:00:00Z" },
      "reviews" => {
        "source_screen" => review.dup,
        "privacy" => review.merge("tmi_dispositions" => []).slice("status", "reviewer_id", "reviewer_kind", "reviewed_at", "policy_ids", "tmi_dispositions"),
        "rights" => review.dup,
        "editorial" => { "status" => "pending", "reviewer_id" => "reviewer-1", "reviewer_kind" => "human", "reviewed_at" => "2026-11-18T12:00:00Z" }
      },
      "research_notes" => { "open_questions" => [], "unsupported_claims_to_avoid" => [] },
      "release" => { "status" => "candidate", "ai_disclosure" => "Synthetic example disclosure", "hold_reasons" => [] }
    }
  end

  def clear_review_gates(value)
    clear = lambda do |review|
      review["status"] = "clear"
      review["reviewer_kind"] = "human"
    end
    clear.call(value["query"]["screen"])
    clear.call(value["sources"][0]["source_screen"])
    clear.call(value["reviews"]["source_screen"])
    clear.call(value["reviews"]["privacy"])
    clear.call(value["reviews"]["rights"])
    value["reviews"]["editorial"]["status"] = "approved"
    value["sources"][0]["rights"] = "cleared"
    value["storyboard"][0]["rights"] = "cleared"
    value["storyboard"][0]["source_context"] = "preserved"
    value["claims"][0]["verification"] = "verified"
    value["claims"][0]["verification_review"] = {
      "status" => "clear", "reviewer_id" => "independent-reviewer", "reviewer_kind" => "human",
      "reviewed_at" => "2026-11-18T12:00:00Z", "policy_ids" => ["independent-claim-verification-v1"]
    }
    value["artifacts"].each do |artifact|
      clear.call(artifact["screen"])
      clear.call(artifact["automated_screen"])
    end
    value
  end

  def replace_artifact_citations(locator)
    package.fetch("artifacts").each do |artifact|
      artifact["content"] = "Synthetic #{artifact.fetch("kind")} content [Claim: claim-001]. Source https://example.org/article at #{locator}. Synthetic example disclosure."
      artifact["sha256"] = Digest::SHA256.hexdigest(artifact.fetch("content").b)
    end
  end
end
