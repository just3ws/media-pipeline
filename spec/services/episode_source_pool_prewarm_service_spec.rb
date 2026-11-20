# frozen_string_literal: true

require "rails_helper"

RSpec.describe EpisodeSourcePoolPrewarmService do
  let(:source_one) do
    {
      "source_id" => "source-art-1", "kind" => "article",
      "canonical_url" => "https://www.just3ws.com/2020/01/01/one/",
      "visibility" => "public", "eligibility" => "approved",
      "rights" => "cleared", "consent" => "not_applicable", "content_revision" => "rev-1"
    }
  end
  let(:source_two) do
    source_one.merge("source_id" => "source-art-2", "canonical_url" => "https://www.just3ws.com/2020/01/02/two/")
  end
  let(:catalog) { { "snapshot_id" => "snap-1", "sources" => [source_one, source_two] } }

  it "skips already-reviewed sources and retrieves and reviews unreviewed public articles" do
    existing = {
      "canonical_url" => source_one["canonical_url"], "content_revision" => "rev-1",
      "content_sha256" => "a" * 64,
      "automated_review" => {
        "policy_id" => EpisodeAutomatedSourceReviewService::POLICY_ID,
        "content_sha256" => "a" * 64, "status" => "clear"
      }
    }
    content_store = double("content_store")
    allow(content_store).to receive(:read).with("source-art-1").and_return(existing)
    allow(content_store).to receive(:read).with("source-art-2").and_return(nil)

    content_service = double("content_service")
    expect(content_service).to receive(:retrieve)
      .with(source_id: "source-art-2", catalog: catalog, scanner_path: "/scanner")
      .and_return(double(stored?: true, content_sha256: "b" * 64))

    reviewer = double("reviewer")
    expect(reviewer).to receive(:review)
      .with(source_id: "source-art-2", expected_content_sha256: "b" * 64, scanner_path: "/scanner")
      .and_return(double(clear?: true))

    result = described_class.new(
      catalog_store: -> { catalog }, content_store: content_store,
      content_service: content_service, reviewer: reviewer
    ).prewarm(limit: 5, scanner_path: "/scanner")

    expect(result).to have_attributes(checked: 1, cleared: 1, held: 0, skipped: 1, error_code: nil)
  end
end
