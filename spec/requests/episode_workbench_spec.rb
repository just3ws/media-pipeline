# frozen_string_literal: true

require "rails_helper"

RSpec.describe "EpisodeWorkbench", type: :request do
  let(:source_id) { "source-#{"e" * 64}" }
  let(:source) do
    {
      "source_id" => source_id, "kind" => "article", "canonical_url" => "https://www.just3ws.com/2020/01/02/example/",
      "visibility" => "public", "eligibility" => "approved", "rights" => "cleared", "consent" => "not_applicable",
      "approved_by" => "local_operator", "approved_at" => "2026-11-18T12:00:00Z", "approval_policy_ids" => ["public-source-review-v1"]
    }
  end
  let(:catalog) do
    { "schema_version" => "1.0", "snapshot_id" => "catalog-ui-1", "refreshed_at" => "2026-11-18T12:00:00Z", "sources" => [source] }
  end
  let(:draft) do
    {
      "schema_version" => "1.0", "thesis_options" => ["A careful hypothesis"],
      "episode_angles" => [{ "title" => "The slow build", "premise" => "A supported premise", "source_ids" => [source_id] }],
      "supported_points" => [{ "text" => "A supported point", "kind" => "source_fact", "source_ids" => [source_id], "locator" => source.fetch("canonical_url") }],
      "open_questions" => [], "unsupported_claims_to_avoid" => []
    }
  end

  before do
    allow(EpisodeSourceCatalogStore).to receive(:read).and_return(catalog)
    allow_any_instance_of(EpisodeResearchRunStore).to receive(:recent).and_return([])
    allow_any_instance_of(EpisodePackageDraftStore).to receive(:recent).and_return([])
  end

  it "renders a mobile 8-Ball workbench with its source and model boundaries" do
    get episode_workbench_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Shake the 8-Ball")
    expect(response.body).to include("eligible sources")
    expect(response.body).to include("loopback local model")
    expect(response.body).to include("Draw and research locally")
  end

  it "does not invoke a provider when the submitted draw has no eligible sources" do
    result = EpisodeWorkbenchService::Result.new(
      status: "held", draw: nil, run_id: nil, error_code: "no_eligible_sources", finding_codes: []
    )
    expect_any_instance_of(EpisodeWorkbenchService).to receive(:run).and_return(result)
    expect(EpisodeResearchProvider).not_to receive(:propose)

    post research_episode_workbench_path, params: {
      workbench: { question: "What is unfinished?", seed: "seed-ui", limit: "1", kinds: ["article"] }
    }

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("No source was drawn")
    expect(response.body).to include("The model was not called")
  end

  it "passes an explicit source-ID allowlist to the reproducible draw" do
    result = EpisodeWorkbenchService::Result.new(
      status: "held", draw: nil, run_id: nil, error_code: "no_eligible_sources", finding_codes: []
    )
    expect_any_instance_of(EpisodeWorkbenchService).to receive(:run).with(
      question: "Compare these public records", seed: "seed-curated", limit: 1,
      filters: hash_including("kinds" => ["article"], "include_source_ids" => [source_id])
    ).and_return(result)

    post research_episode_workbench_path, params: {
      workbench: {
        question: "Compare these public records", seed: "seed-curated", limit: "1",
        kinds: ["article"], include_source_ids: "#{source_id}"
      }
    }

    expect(response).to have_http_status(:unprocessable_content)
  end

  it "redirects a stored research candidate to its review page" do
    result = EpisodeWorkbenchService::Result.new(
      status: "draft_requires_human_review", draw: nil, run_id: "episode-run-#{"f" * 32}",
      error_code: nil, finding_codes: []
    )
    expect_any_instance_of(EpisodeWorkbenchService).to receive(:run).and_return(result)

    post research_episode_workbench_path, params: {
      workbench: { question: "What is unfinished?", seed: "seed-ui", limit: "1", kinds: ["article"] }
    }

    expect(response).to redirect_to(episode_workbench_run_path(result.run_id))
  end

  it "shows the model disclosure, source citation, and fact-check decision controls" do
    run_id = "episode-run-#{"f" * 32}"
    run = {
      "schema_version" => "1.0", "run_id" => run_id, "status" => "draft_requires_human_review",
      "catalog_snapshot_id" => "catalog-ui-1", "draw_id" => "draw-ui-1", "seed" => "seed-ui",
      "filters" => { "kinds" => ["article"], "topics" => [], "exclude_source_ids" => [] }, "limit" => 1,
      "selected_source_ids" => [source_id], "alternate_source_ids" => [], "question" => "What is unfinished?",
      "question_sha256" => "a" * 64, "draft" => draft, "result_sha256" => "b" * 64,
      "provider" => "loopback_local", "model" => "synthetic-model",
      "created_at" => "2026-11-18T12:00:00Z", "review" => nil
    }
    allow_any_instance_of(EpisodeResearchRunStore).to receive(:read).with(run_id).and_return(run)

    get episode_workbench_run_path(run_id)

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("AI-assisted research draft")
    expect(response.body).to include("The slow build")
    expect(response.body).to include(source.fetch("canonical_url"))
    expect(response.body).to include("Keep for separate fact-checking")
    expect(response.body).to include("does not approve a public episode")
  end

  it "records candidate review against the structured result hash" do
    expect_any_instance_of(EpisodeWorkbenchService).to receive(:review).with(
      run_id: "episode-run-#{"f" * 32}", expected_result_sha256: "b" * 64, decision: "develop"
    ).and_return(true)

    post review_episode_workbench_run_path("episode-run-#{"f" * 32}"), params: {
      review: { result_sha256: "b" * 64, decision: "develop" }
    }

    expect(response).to redirect_to(episode_workbench_run_path("episode-run-#{"f" * 32}"))
    expect(flash[:notice]).to include("separate fact-checking")
  end

  it "creates a package draft only through the package drafting service" do
    result = EpisodePackageDraftService::Result.new(
      status: "draft_requires_human_review", package_id: "episode-#{"a" * 24}",
      error_code: nil, finding_codes: []
    )
    expect_any_instance_of(EpisodePackageDraftService).to receive(:build).with(
      run_id: "episode-run-#{"f" * 32}"
    ).and_return(result)

    post draft_episode_workbench_run_path("episode-run-#{"f" * 32}")

    expect(response).to redirect_to(episode_workbench_package_path(result.package_id))
  end

  it "shows a package candidate with its pending human reviews and safely escaped text" do
    package_id = "episode-#{"a" * 24}"
    package = {
      "episode_id" => package_id,
      "provenance" => { "provider" => "loopback_local", "model" => "local-model" },
      "query" => { "corpus_snapshot" => "catalog-ui-1" },
      "release" => { "ai_disclosure" => "AI-assisted draft disclosure" },
      "artifacts" => [
        { "kind" => "article", "content" => "<script>do not execute</script>", "automated_screen" => { "status" => "clear" }, "screen" => { "status" => "pending" } },
        { "kind" => "episode_script", "content" => "HOST NARRATION", "automated_screen" => { "status" => "clear" }, "screen" => { "status" => "pending" } }
      ],
      "claims" => [],
      "sources" => [],
      "storyboard" => []
    }
    allow_any_instance_of(EpisodePackageDraftStore).to receive(:read).with(package_id).and_return({
      "schema_version" => "1.0", "package_id" => package_id, "status" => "candidate",
      "package_sha256" => "c" * 64, "package" => package, "review" => nil
    })

    get episode_workbench_package_path(package_id)

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("pending")
    expect(response.body).to include("&lt;script&gt;do not execute&lt;/script&gt;")
    expect(response.body).not_to include("<script>do not execute</script>")
  end

  it "shows only the redacted tombstone after a package is held" do
    package_id = "episode-#{"a" * 24}"
    allow_any_instance_of(EpisodePackageDraftStore).to receive(:read).with(package_id).and_return({
      "schema_version" => "1.0", "package_id" => package_id, "status" => "held",
      "source_ids" => [source_id], "package_sha256" => "c" * 64, "package" => nil, "review" => { "status" => "held" }
    })

    get episode_workbench_package_path(package_id)

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Package held and removed")
    expect(response.body).not_to include("article/script content")
  end

  it "saves a human claim review only with the current package hash and explicit confirmation" do
    package_id = "episode-#{"a" * 24}"
    allow_any_instance_of(EpisodePackageDraftStore).to receive(:read).with(package_id).and_return({
      "status" => "selected_for_fact_check"
    })
    expect_any_instance_of(EpisodePackageDraftStore).to receive(:record_review).with(
      package_id: package_id, expected_package_sha256: "c" * 64, review_type: "claim",
      decision: "verified", claim_id: "claim-001", confirmed: true
    ).and_return(true)

    post review_episode_workbench_package_path(package_id), params: {
      review: {
        package_sha256: "c" * 64, review_type: "claim", decision: "verified",
        claim_id: "claim-001", confirmed: "1"
      }
    }

    expect(response).to redirect_to(episode_workbench_package_path(package_id))
    expect(flash[:notice]).to include("package hash changed")
  end

  it "shows hash-bound claim, privacy, rights, and editorial review controls after selection" do
    package_id = "episode-#{"a" * 24}"
    package = {
      "episode_id" => package_id,
      "provenance" => { "provider" => "loopback_local", "model" => "local-model", "writing" => { "provider" => "loopback_local", "model" => "local-model" } },
      "query" => { "corpus_snapshot" => "catalog-ui-1" },
      "release" => { "ai_disclosure" => "AI-assisted draft disclosure" },
      "artifacts" => [
        { "kind" => "article", "content" => "Draft article", "automated_screen" => { "status" => "clear" }, "screen" => { "status" => "pending" } },
        { "kind" => "episode_script", "content" => "Draft script", "automated_screen" => { "status" => "clear" }, "screen" => { "status" => "pending" } }
      ],
      "claims" => [{
        "claim_id" => "claim-001", "text" => "Claim text", "kind" => "source_fact",
        "verification" => "unverified", "evidence" => [{ "source_id" => source_id, "locator" => "passage:1" }]
      }],
      "sources" => [{ "source_id" => source_id, "canonical_url" => source.fetch("canonical_url") }],
      "storyboard" => [],
      "reviews" => {
        "privacy" => { "status" => "pending" }, "rights" => { "status" => "pending" },
        "editorial" => { "status" => "pending" }
      }
    }
    allow_any_instance_of(EpisodePackageDraftStore).to receive(:read).with(package_id).and_return({
      "schema_version" => "1.0", "package_id" => package_id, "status" => "selected_for_fact_check",
      "source_ids" => [source_id], "package_sha256" => "c" * 64, "package" => package, "review" => {}
    })

    get episode_workbench_package_path(package_id)

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Mark claim verified", "Privacy and TMI", "Rights and consent", "Editorial approval")
    expect(response.body).to include("current package hash")
    expect(response.body).to include("Writing model")
  end

  it "does not echo a flagged human revision into the response" do
    package_id = "episode-#{"a" * 24}"
    flagged_text = "synthetic private detail that must not be echoed"
    result = EpisodePackageRevisionService::Result.new(
      status: "held", error_code: "artifact_screen_review_required", finding_codes: ["private-context-marker"]
    )
    expect_any_instance_of(EpisodePackageRevisionService).to receive(:revise).with(
      package_id: package_id, expected_package_sha256: "c" * 64,
      article_content: "Clean candidate edit", script_content: flagged_text
    ).and_return(result)

    post revise_episode_workbench_package_path(package_id), params: {
      revision: {
        package_sha256: "c" * 64, article_content: "Clean candidate edit", script_content: flagged_text
      }
    }

    expect(response).to redirect_to(episode_workbench_package_path(package_id))
    expect(flash[:alert]).to include("private-context-marker")
    expect(flash[:alert]).not_to include(flagged_text)
    expect(request.filtered_parameters.dig("revision", "script_content")).to eq("[FILTERED]")
  end

  it "keeps render approval separate from upload and publication" do
    package_id = "episode-#{"a" * 24}"
    approval = EpisodePackageApprovalService::Result.new(
      status: "approved_for_render", package_id: package_id, package_sha256: "d" * 64, error_codes: []
    )
    expect_any_instance_of(EpisodePackageApprovalService).to receive(:approve).with(
      package_id: package_id, expected_package_sha256: "c" * 64
    ).and_return(approval)

    post review_episode_workbench_package_path(package_id), params: {
      review: { package_sha256: "c" * 64, decision: "approve_for_render" }
    }

    expect(response).to redirect_to(episode_workbench_package_path(package_id))
    expect(flash[:notice]).to include("approved for local rendering")
    expect(flash[:notice]).to include("not been staged or published")
  end
end
