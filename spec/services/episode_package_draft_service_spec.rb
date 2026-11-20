# frozen_string_literal: true

require "rails_helper"

RSpec.describe EpisodePackageDraftService do
  let(:source_id) { "source-#{"a" * 64}" }
  let(:content) { "Passage 1:\nSection: Context\nReviewed public passage." }
  let(:content_sha256) { Digest::SHA256.hexdigest(content.b) }
  let(:locator) { "passage:1@sha256:#{content_sha256}" }
  let(:source) do
    {
      "source_id" => source_id, "kind" => "article",
      "canonical_url" => "https://www.just3ws.com/2020/01/02/example/",
      "visibility" => "public", "eligibility" => "approved", "rights" => "cleared",
      "consent" => "not_applicable", "topics" => ["craft"],
      "locator" => { "type" => "public_record", "value" => "https://www.just3ws.com/2020/01/02/example/" },
      "evidence_locators" => [locator],
      "source_screen" => {
        "status" => "clear", "reviewer_id" => "local_operator", "reviewer_kind" => "human",
        "reviewed_at" => "2026-11-18T12:00:00Z", "policy_ids" => EpisodeSourceContentStore::REVIEW_POLICY_IDS,
        "content_sha256" => content_sha256
      }
    }
  end
  let(:catalog) do
    {
      "schema_version" => "1.0", "snapshot_id" => "catalog-draft-1",
      "refreshed_at" => "2026-11-18T12:00:00Z",
      "sources" => [source.slice("source_id", "kind", "canonical_url", "visibility", "eligibility", "rights", "consent", "parent_source_id")
        .merge("approved_by" => "reviewer-1", "approved_at" => "2026-11-18T12:00:00Z", "approval_policy_ids" => ["public-source-v1"])]
    }
  end
  let(:run_id) { "episode-run-#{"b" * 32}" }
  let(:run) do
    {
      "run_id" => run_id, "status" => "draft_requires_human_review",
      "catalog_snapshot_id" => "catalog-draft-1", "draw_id" => "draw-draft-1", "seed" => "repeatable-seed",
      "selected_source_ids" => [source_id], "question" => "What does the source leave unresolved?",
      "provider" => "loopback_local", "model" => "synthetic-local-model",
      "draft" => {
        "episode_angles" => [{ "title" => "The unfinished thread", "premise" => "One possibility is a slow shift." }],
        "supported_points" => [{
          "text" => "A supported observation.", "kind" => "source_fact",
          "source_ids" => [source_id], "locator" => locator
        }],
        "open_questions" => ["What evidence would settle this?"],
        "unsupported_claims_to_avoid" => ["Do not infer an outcome."]
      },
      "review" => { "status" => "selected_for_fact_check" }
    }
  end
  let(:run_store) { double(read: run) }
  let(:catalog_store) { double(read: catalog) }
  let(:content_service) do
    review = {
      "source_id" => source_id, "status" => "clear", "reviewer_kind" => "human",
      "reviewed_at" => "2026-11-18T12:00:00Z", "policy_ids" => ["public-source-v1"], "content_sha256" => content_sha256
    }
    double(model_input_record: { "source" => source, "content" => content, "human_review" => review })
  end
  let(:scanner) do
    Class.new do
      def self.screen(_text, scanner_path:)
        EpisodeArtifactScreenService::Result.new(status: "no_patterns_detected", findings: [], error_code: nil)
      end
    end
  end
  let(:temporary_root) { Dir.mktmpdir("episode-package-draft") }
  let(:draft_store) { EpisodePackageDraftStore.new(storage_root: temporary_root) }
  let(:writing_provider) do
    Class.new do
      def self.write(question:, angle:, claims:, source_inputs:, source_catalog:, scanner_path:)
        draft = {
          "article_intro" => "A short opening grounded in the reviewed material.",
          "article_treatments" => claims.map { |claim| { "claim_id" => claim.fetch("claim_id"), "text" => claim.fetch("text") } },
          "script_opening" => question,
          "script_treatments" => claims.map { |claim| { "claim_id" => claim.fetch("claim_id"), "text" => claim.fetch("text") } },
          "closing" => "What would you investigate next?"
        }
        EpisodeWritingProvider::Result.new(
          status: "draft_requires_human_review", draft: draft, error_code: nil, finding_codes: [],
          provider: "loopback_local", model: "synthetic-local-model"
        )
      end
    end
  end
  let(:service) do
    described_class.new(
      run_store: run_store, catalog_store: catalog_store, content_service: content_service,
      draft_store: draft_store, scanner: scanner, writing_provider: writing_provider, clock: -> { Time.utc(2026, 11, 18, 14) }
    )
  end

  after { FileUtils.remove_entry(temporary_root) }

  it "builds a source-linked article and short episode script while keeping all release reviews pending" do
    result = service.build(run_id: run_id, scanner_path: "/synthetic/scanner")

    expect(result).to have_attributes(status: "draft_requires_human_review", created?: true)
    record = draft_store.read(result.package_id)
    package = record.fetch("package")
    article, script = package.fetch("artifacts")

    expect(article.fetch("kind")).to eq("article")
    expect(article.fetch("content")).to include(EpisodePackageDraftService::AI_DISCLOSURE)
    expect(article.fetch("content")).to include(source.fetch("canonical_url"), locator, "Proposed source fact")
    expect(script.fetch("kind")).to eq("episode_script")
    expect(script.fetch("content")).to include("AI NARRATOR", "not a direct quotation", locator)
    expect(article.fetch("content")).to include("AI 8-Ball provenance", run.fetch("draw_id"), run.fetch("seed"), run.fetch("catalog_snapshot_id"))
    expect(package.dig("claims", 0, "verification")).to eq("unverified")
    expect(package.dig("reviews", "privacy", "status")).to eq("pending")
    expect(package.dig("reviews", "rights", "status")).to eq("pending")
    expect(package.dig("reviews", "editorial", "status")).to eq("pending")
    expect(package.dig("release", "status")).to eq("candidate")
    beat = package.fetch("storyboard").first
    expect(beat.fetch("visual_treatment")).to eq("original_graphic")
    expect(beat.fetch("what_viewers_see")).to include("citation card")
    expect(beat.fetch("voice_treatment")).to eq("synthetic_narration")
    expect(beat.fetch("what_viewers_hear")).to include("synthetic AI narration", "audio not yet made")
    expect(beat.fetch("story_relevance")).to include("unverified")
    expect(JSON.generate(package)).not_to include("Reviewed public passage.")
    expect(EpisodePackageContract.validate(package)).to be_valid
    expect(package.dig("provenance", "research_prompt_version")).to eq(EpisodeResearchProvider::PROMPT_VERSION)
    expect(package.dig("provenance", "writing_prompt_version")).to eq(EpisodeWritingProvider::PROMPT_VERSION)
    path = File.join(temporary_root, "#{result.package_id}.json")
    expect(File.stat(path).mode & 0o777).to eq(0o600)
    expect(File.stat(temporary_root).mode & 0o777).to eq(0o700)
  end

  it "requires the prior human selection for separate fact-checking" do
    run["review"] = nil

    expect(content_service).not_to receive(:model_input_record)
    expect(draft_store).not_to receive(:write)
    expect(service.build(run_id: run_id).error_code).to eq("fact_check_selection_required")
  end

  it "carries commit, file, line, and reviewed excerpt hash into a code-based episode package" do
    commit = "d" * 40
    code_url = "https://github.com/just3ws/example/blob/#{commit}/lib/example.rb#L12-L24"
    code_locator = "lines:12-24@commit:#{commit}@sha256:#{content_sha256}"
    source.merge!(
      "kind" => "github_file", "canonical_url" => code_url, "content_revision" => commit,
      "parent_source_id" => "source-#{"e" * 64}",
      "locator" => { "type" => "commit_file_lines", "value" => code_url },
      "evidence_locators" => [code_locator]
    )
    run.fetch("draft").fetch("supported_points").first["locator"] = code_locator
    allow(catalog_store).to receive(:read).and_return(catalog)

    result = service.build(run_id: run_id, scanner_path: "/synthetic/scanner")
    package = draft_store.read(result.package_id).fetch("package")

    expect(package.dig("sources", 0)).to include(
      "kind" => "github_file", "canonical_url" => code_url,
      "locator" => { "type" => "commit_file_lines", "value" => code_url },
      "evidence_locators" => [code_locator]
    )
    expect(package.dig("claims", 0, "evidence", 0, "locator")).to eq(code_locator)
    expect(package.fetch("artifacts").map { |artifact| artifact.fetch("content") }.join)
      .to include(code_url, code_locator)
  end

  it "holds on stale catalog snapshots or missing current source reviews" do
    allow(catalog_store).to receive(:read).and_return(catalog.merge("snapshot_id" => "new-snapshot"))
    expect(service.build(run_id: run_id).error_code).to eq("catalog_snapshot_changed")

    allow(catalog_store).to receive(:read).and_return(catalog)
    allow(content_service).to receive(:model_input_record).and_return(nil)
    expect(service.build(run_id: run_id).error_code).to eq("source_content_review_required")
  end

  it "holds if a content adapter returns a different source identity than the draw" do
    mismatched = { "source" => source.merge("source_id" => "source-#{"f" * 64}"), "content" => content, "human_review" => {} }
    allow(content_service).to receive(:model_input_record).and_return(mismatched)

    expect(service.build(run_id: run_id).error_code).to eq("source_content_identity_mismatch")
    expect(draft_store.recent).to eq([])
  end

  it "stores no generated artifact when the local surface scanner holds it" do
    flagged_scanner = Class.new do
      def self.screen(_text, scanner_path:)
        finding = { "detector" => "sensitive-context", "category" => "personal-context", "risk" => "medium" }
        EpisodeArtifactScreenService::Result.new(status: "review_required", findings: [finding], error_code: nil)
      end
    end
    flagged_service = described_class.new(
      run_store: run_store, catalog_store: catalog_store, content_service: content_service,
      draft_store: draft_store, scanner: flagged_scanner
    )

    result = flagged_service.build(run_id: run_id, scanner_path: "/synthetic/scanner")

    expect(result.status).to eq("held")
    expect(result.finding_codes).to eq(["sensitive-context"])
    expect(draft_store.recent).to eq([])
  end

  it "screens the article and script separately before writing the package" do
    clean = EpisodeArtifactScreenService::Result.new(status: "no_patterns_detected", findings: [], error_code: nil)
    finding = { "detector" => "private-context", "category" => "private-context", "risk" => "high" }
    held = EpisodeArtifactScreenService::Result.new(status: "review_required", findings: [finding], error_code: nil)
    scanner = double(screen: clean)
    allow(scanner).to receive(:screen).and_return(clean, clean, held)
    screened_service = described_class.new(
      run_store: run_store, catalog_store: catalog_store, content_service: content_service,
      draft_store: draft_store, scanner: scanner, writing_provider: writing_provider
    )

    result = screened_service.build(run_id: run_id, scanner_path: "/synthetic/scanner")

    expect(result.status).to eq("held")
    expect(result.finding_codes).to eq(["private-context"])
    expect(draft_store.recent).to eq([])
  end

  it "scrubs the article and script when a human holds the package" do
    package_result = service.build(run_id: run_id, scanner_path: "/synthetic/scanner")
    record = draft_store.read(package_result.package_id)

    expect(draft_store.review(
      package_id: package_result.package_id, expected_package_sha256: record.fetch("package_sha256"), decision: "hold"
    )).to be(true)
    held = draft_store.read(package_result.package_id)
    expect(held.fetch("status")).to eq("held")
    expect(held["package"]).to be_nil
    expect(held.dig("review", "status")).to eq("held")
    expect(held.fetch("package_sha256")).to eq(record.fetch("package_sha256"))
    expect(held.fetch("source_ids")).to eq([source_id])
  end

  it "requires the exact package hash for review and records fact-check selection without approving release" do
    package_result = service.build(run_id: run_id, scanner_path: "/synthetic/scanner")
    record = draft_store.read(package_result.package_id)

    expect(draft_store.review(
      package_id: package_result.package_id, expected_package_sha256: "0" * 64, decision: "develop"
    )).to be(false)
    expect(draft_store.review(
      package_id: package_result.package_id, expected_package_sha256: record.fetch("package_sha256"), decision: "develop"
    )).to be(true)

    selected = draft_store.read(package_result.package_id)
    expect(selected.fetch("status")).to eq("selected_for_fact_check")
    expect(selected.dig("package", "release", "status")).to eq("candidate")
    expect(selected.dig("package", "claims", 0, "verification")).to eq("unverified")
  end

  it "records hash-bound claim, privacy, rights, and editorial reviews before release validation" do
    package_result = service.build(run_id: run_id, scanner_path: "/synthetic/scanner")
    candidate = draft_store.read(package_result.package_id)
    expect(EpisodePackageContract.validate(
      candidate.fetch("package"), release_ready: true, source_catalog: catalog
    ).error_codes).to include("claim_unverified", "privacy_review_pending", "rights_review_pending", "editorial_review_pending")

    expect(draft_store.review(
      package_id: package_result.package_id, expected_package_sha256: candidate.fetch("package_sha256"), decision: "develop"
    )).to be(true)
    selected = draft_store.read(package_result.package_id)
    expect(draft_store.record_review(
      package_id: package_result.package_id, expected_package_sha256: "0" * 64,
      review_type: "claim", claim_id: "claim-001", decision: "verified", confirmed: true
    )).to be(false)
    expect(draft_store.record_review(
      package_id: package_result.package_id, expected_package_sha256: selected.fetch("package_sha256"),
      review_type: "claim", claim_id: "claim-001", decision: "verified", confirmed: false
    )).to be(false)
    expect(draft_store.record_review(
      package_id: package_result.package_id, expected_package_sha256: selected.fetch("package_sha256"),
      review_type: "claim", claim_id: "claim-001", decision: "verified", confirmed: true
    )).to be(true)

    %w[privacy rights].each do |review_type|
      selected = draft_store.read(package_result.package_id)
      expect(draft_store.record_review(
        package_id: package_result.package_id, expected_package_sha256: selected.fetch("package_sha256"),
        review_type: review_type, decision: "clear", confirmed: true
      )).to be(true)
    end
    selected = draft_store.read(package_result.package_id)
    expect(draft_store.record_review(
      package_id: package_result.package_id, expected_package_sha256: selected.fetch("package_sha256"),
      review_type: "editorial", decision: "approved", confirmed: true
    )).to be(true)

    reviewed = draft_store.read(package_result.package_id)
    package = reviewed.fetch("package")
    expect(package.dig("claims", 0, "verification")).to eq("verified")
    expect(package.dig("reviews", "privacy", "status")).to eq("clear")
    expect(package.dig("reviews", "rights", "status")).to eq("clear")
    expect(package.dig("reviews", "editorial", "status")).to eq("approved")
    expect(package.fetch("artifacts").all? { |artifact| artifact.dig("screen", "status") == "clear" }).to be(true)
    expect(package.dig("storyboard", 0, "source_context")).to eq("preserved")
    expect(reviewed.fetch("package_sha256")).not_to eq(candidate.fetch("package_sha256"))

    approval = EpisodePackageApprovalService.new(
      store: draft_store, catalog_store: catalog_store, clock: -> { Time.utc(2026, 11, 18, 16) }
    ).approve(package_id: package_result.package_id, expected_package_sha256: reviewed.fetch("package_sha256"))
    expect(approval).to be_approved
    approved = draft_store.read(package_result.package_id)
    expect(approved.fetch("status")).to eq("approved_for_render")
    expect(approved.dig("package", "release", "status")).to eq("approved")
    expect(EpisodePackageContract.validate(
      approved.fetch("package"), release_ready: true, source_catalog: catalog
    )).to be_valid
  end

  it "scrubs the package when a privacy or rights reviewer records a hold" do
    package_result = service.build(run_id: run_id, scanner_path: "/synthetic/scanner")
    candidate = draft_store.read(package_result.package_id)
    draft_store.review(
      package_id: package_result.package_id, expected_package_sha256: candidate.fetch("package_sha256"), decision: "develop"
    )
    selected = draft_store.read(package_result.package_id)

    expect(draft_store.record_review(
      package_id: package_result.package_id, expected_package_sha256: selected.fetch("package_sha256"),
      review_type: "privacy", decision: "hold", confirmed: true
    )).to be(true)
    held = draft_store.read(package_result.package_id)
    expect(held.fetch("status")).to eq("held")
    expect(held["package"]).to be_nil
    expect(held.dig("review", "hold_code")).to eq("privacy_review_hold")
  end

  it "screens and stores paired article/script edits while resetting all content-dependent reviews" do
    package_result = service.build(run_id: run_id, scanner_path: "/synthetic/scanner")
    candidate = draft_store.read(package_result.package_id)
    draft_store.review(
      package_id: package_result.package_id, expected_package_sha256: candidate.fetch("package_sha256"), decision: "develop"
    )
    selected = draft_store.read(package_result.package_id)
    original = selected.fetch("package").fetch("artifacts")
    article = original.find { |artifact| artifact.fetch("kind") == "article" }.fetch("content") + "\n\nHuman clarity edit."
    script = original.find { |artifact| artifact.fetch("kind") == "episode_script" }.fetch("content") + "\n\nHuman narration edit."
    revision_service = EpisodePackageRevisionService.new(
      store: draft_store, scanner: scanner, clock: -> { Time.utc(2026, 11, 18, 15) }
    )

    result = revision_service.revise(
      package_id: package_result.package_id, expected_package_sha256: selected.fetch("package_sha256"),
      article_content: article, script_content: script, scanner_path: "/synthetic/scanner"
    )

    expect(result).to be_revised
    revised = draft_store.read(package_result.package_id)
    package = revised.fetch("package")
    expect(revised.fetch("package_sha256")).not_to eq(selected.fetch("package_sha256"))
    expect(package.dig("claims", 0, "verification")).to eq("unverified")
    expect(package.dig("reviews", "privacy", "status")).to eq("pending")
    expect(package.dig("reviews", "rights", "status")).to eq("pending")
    expect(package.dig("reviews", "editorial", "status")).to eq("pending")
    expect(package.fetch("artifacts").map { |artifact| artifact.fetch("content") }).to include(article, script)
    expect(package.fetch("artifacts").all? { |artifact| artifact.dig("screen", "status") == "pending" }).to be(true)
    expect(EpisodePackageContract.validate(package)).to be_valid
  end

  it "does not store or echo a screened revision that raises a pattern finding" do
    package_result = service.build(run_id: run_id, scanner_path: "/synthetic/scanner")
    candidate = draft_store.read(package_result.package_id)
    draft_store.review(
      package_id: package_result.package_id, expected_package_sha256: candidate.fetch("package_sha256"), decision: "develop"
    )
    selected = draft_store.read(package_result.package_id)
    flagged_text = "synthetic private detail that must not persist"
    clean = EpisodeArtifactScreenService::Result.new(status: "no_patterns_detected", findings: [], error_code: nil)
    finding = { "detector" => "private-context-marker", "category" => "private-context", "risk" => "high" }
    held = EpisodeArtifactScreenService::Result.new(status: "review_required", findings: [finding], error_code: nil)
    screened_scanner = double(screen: clean)
    allow(screened_scanner).to receive(:screen).and_return(clean, held)
    revision_service = EpisodePackageRevisionService.new(store: draft_store, scanner: screened_scanner)

    result = revision_service.revise(
      package_id: package_result.package_id, expected_package_sha256: selected.fetch("package_sha256"),
      article_content: "Clean revised article", script_content: flagged_text, scanner_path: "/synthetic/scanner"
    )

    expect(result.status).to eq("held")
    expect(result.finding_codes).to eq(["private-context-marker"])
    after_screen = draft_store.read(package_result.package_id)
    expect(after_screen.fetch("package_sha256")).to eq(selected.fetch("package_sha256"))
    expect(JSON.generate(after_screen)).not_to include(flagged_text)
  end

  it "rejects claims whose passage locator is outside the source revision" do
    run["draft"]["supported_points"][0]["locator"] = "passage:9@sha256:#{"f" * 64}"

    result = service.build(run_id: run_id, scanner_path: "/synthetic/scanner")

    expect(result.error_code).to eq("research_evidence_locator_invalid")
    expect(draft_store.recent).to eq([])
  end
end
