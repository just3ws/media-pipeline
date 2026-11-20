# frozen_string_literal: true

require "rails_helper"

RSpec.describe "EpisodeSources", type: :request do
  let(:catalog) do
    {
      "schema_version" => "1.0", "snapshot_id" => "catalog-ui-001", "refreshed_at" => "2026-11-18T12:00:00Z",
      "sources" => [{
        "source_id" => "source-article-001", "kind" => "article",
        "canonical_url" => "https://www.just3ws.com/2020/01/02/example/",
        "visibility" => "public", "eligibility" => "candidate", "rights" => "pending", "consent" => "not_applicable"
      }]
    }
  end

  before do
    allow(EpisodeSourceCatalogStore).to receive(:read).and_return(catalog)
  end

  it "renders a mobile-friendly review surface with explicit review boundaries" do
    get episode_sources_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Public source review")
    expect(response.body).to include("does not authenticate reviewer identity")
    expect(response.body).to include("content hash")
    expect(response.body).to include("https://www.just3ws.com/2020/01/02/example/")
    expect(response.body).to include("Approve for source selection")
  end

  it "records a source review through the local operator review service" do
    result = EpisodeSourceReviewService::Result.new(
      status: "saved", source_id: "source-article-001", snapshot_id: "catalog-ui-002", error_code: nil
    )
    expect(EpisodeSourceReviewService).to receive(:review).with(
      source_id: "source-article-001", expected_snapshot_id: "catalog-ui-001", decision: "approve",
      visibility: "public", rights: "cleared", consent: "not_applicable", hold_code: nil
    ).and_return(result)

    post review_episode_source_path("source-article-001"), params: {
      review: {
        expected_snapshot_id: "catalog-ui-001", decision: "approve", visibility: "public",
        rights: "cleared", consent: "not_applicable", hold_code: ""
      }
    }

    expect(response).to redirect_to(episode_sources_path(status: "candidate"))
    follow_redirect!
    expect(response.body).to include("Source decision recorded as local_operator")
  end

  it "offers content review only after catalog eligibility approval" do
    approved_catalog = catalog.deep_dup
    approved_catalog["sources"][0].merge!(
      "eligibility" => "approved", "rights" => "cleared", "approved_by" => "local_operator",
      "approved_at" => "2026-11-18T12:00:00Z", "approval_policy_ids" => ["public-source-review-v1"]
    )
    allow(EpisodeSourceCatalogStore).to receive(:read).and_return(approved_catalog)

    get episode_sources_path(status: "approved")

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Open content review")
  end

  it "renders screened source text and exact-hash review controls" do
    approved_catalog = catalog.deep_dup
    approved_catalog["sources"][0].merge!(
      "eligibility" => "approved", "rights" => "cleared", "approved_by" => "local_operator",
      "approved_at" => "2026-11-18T12:00:00Z", "approval_policy_ids" => ["public-source-review-v1"]
    )
    allow(EpisodeSourceCatalogStore).to receive(:read).and_return(approved_catalog)
    record = {
      "canonical_url" => approved_catalog.dig("sources", 0, "canonical_url"), "content_revision" => nil,
      "content_sha256" => "a" * 64, "text" => "Text requiring audience-specific TMI review.",
      "fetched_at" => "2026-11-18T12:00:00Z", "scan_status" => "no_patterns_detected", "review" => nil
    }
    allow_any_instance_of(EpisodeSourceContentStore).to receive(:read).and_return(record)

    get episode_source_path("source-article-001")

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Text requiring audience-specific TMI review.")
    expect(response.body).to include("content_review[content_sha256]")
    expect(response.body).to include("no-pattern result is not privacy clearance")
  end

  it "records a content review against the submitted content hash" do
    result = EpisodeSourceContentService::Result.new(
      status: "review_recorded", source_id: "source-article-001", content_sha256: "a" * 64,
      finding_codes: [], error_code: nil
    )
    expect_any_instance_of(EpisodeSourceContentService).to receive(:review).with(
      source_id: "source-article-001", expected_content_sha256: "a" * 64, decision: "clear", hold_code: nil
    ).and_return(result)

    post content_review_episode_source_path("source-article-001"), params: {
      content_review: { content_sha256: "a" * 64, decision: "clear", hold_code: "" }
    }

    expect(response).to redirect_to(episode_source_path("source-article-001"))
    expect(flash[:notice]).to include("Content review recorded as local_operator")
  end

  it "explains held text was discarded" do
    approved_catalog = catalog.deep_dup
    approved_catalog["sources"][0].merge!(
      "eligibility" => "approved", "rights" => "cleared", "approved_by" => "local_operator",
      "approved_at" => "2026-11-18T12:00:00Z", "approval_policy_ids" => ["public-source-review-v1"]
    )
    allow(EpisodeSourceCatalogStore).to receive(:read).and_return(approved_catalog)
    record = {
      "canonical_url" => approved_catalog.dig("sources", 0, "canonical_url"), "content_revision" => nil,
      "content_sha256" => "a" * 64, "text" => nil,
      "fetched_at" => "2026-11-18T12:00:00Z", "scan_status" => "no_patterns_detected",
      "review" => { "status" => "held", "hold_code" => "sensitive_context" }
    }
    allow_any_instance_of(EpisodeSourceContentStore).to receive(:read).and_return(record)

    get episode_source_path("source-article-001")

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Content held and removed from local storage")
    expect(response.body).not_to include("content_review[decision]")
  end

  it "offers revision-pinned code selection only from an approved public repository" do
    repository_catalog = github_repository_catalog
    allow(EpisodeSourceCatalogStore).to receive(:read).and_return(repository_catalog)
    allow_any_instance_of(EpisodeSourceContentStore).to receive(:read).and_return(nil)

    get episode_source_path(repository_catalog.dig("sources", 0, "source_id"))

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Add a revision-pinned code file")
    expect(response.body).to include("code_file[path]")
    expect(response.body).to include("code_file[start_line]")
    expect(response.body).to include("code_file[end_line]")
    expect(response.body).to include("code_file[expected_snapshot_id]")
    expect(response.body).to include("content screening and audience review before model use")
  end

  it "creates a file candidate through the snapshot-bound code source service" do
    repository_catalog = github_repository_catalog
    allow(EpisodeSourceCatalogStore).to receive(:read).and_return(repository_catalog)
    result = EpisodeGithubFileSourceService::Result.new(
      status: "created", source_id: "source-#{"b" * 64}", snapshot_id: "catalog-#{"c" * 24}", error_code: nil
    )
    expect_any_instance_of(EpisodeGithubFileSourceService).to receive(:add).with(
      repository_source_id: repository_catalog.dig("sources", 0, "source_id"),
      path: "lib/example.rb", start_line: 12, end_line: 24,
      expected_snapshot_id: repository_catalog.fetch("snapshot_id")
    ).and_return(result)

    post add_code_file_episode_source_path(repository_catalog.dig("sources", 0, "source_id")), params: {
      code_file: {
        expected_snapshot_id: repository_catalog.fetch("snapshot_id"), path: "lib/example.rb",
        start_line: "12", end_line: "24"
      }
    }

    expect(response).to redirect_to(episode_sources_path(status: "candidate", kind: "github_file"))
    expect(flash[:notice]).to include("Review its rights")
  end

  private

  def github_repository_catalog
    commit = "d" * 40
    canonical_url = "https://github.com/just3ws/example"
    repository = {
      "source_id" => "source-#{Digest::SHA256.hexdigest(canonical_url)}", "kind" => "github_repository",
      "canonical_url" => canonical_url, "content_revision" => commit, "visibility" => "public",
      "eligibility" => "approved", "rights" => "cleared", "consent" => "not_applicable",
      "approved_by" => "local_operator", "approved_at" => "2026-11-18T12:00:00Z",
      "approval_policy_ids" => ["public-source-review-v1"],
      "locators" => [{ "type" => "repository_commit", "url" => "#{canonical_url}/commit/#{commit}", "commit" => commit }]
    }
    sources = [repository]
    { "schema_version" => "1.0", "snapshot_id" => EpisodeSourceCatalogSnapshot.id(sources),
      "refreshed_at" => "2026-11-18T12:00:00Z", "sources" => sources }
  end
end
