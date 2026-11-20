# frozen_string_literal: true

require "rails_helper"

RSpec.describe EpisodeSourceAuthorizationService do
  let(:article) do
    {
      "source_id" => "source-#{"a" * 64}", "kind" => "article",
      "canonical_url" => "https://www.just3ws.com/2020/01/02/example/",
      "visibility" => "public", "eligibility" => "candidate", "rights" => "pending", "consent" => "not_applicable"
    }
  end
  let(:interview) do
    article.merge(
      "source_id" => "source-#{"b" * 64}", "kind" => "interview",
      "canonical_url" => "https://www.just3ws.com/interviews/example/", "consent" => "pending"
    )
  end
  let(:public_video) do
    article.merge(
      "source_id" => "source-#{"c" * 64}", "kind" => "public_video",
      "canonical_url" => "https://www.just3ws.com/videos/example/", "consent" => "pending"
    )
  end
  let(:catalog) do
    { "schema_version" => "1.0", "snapshot_id" => "snapshot-before",
      "refreshed_at" => "2026-11-18T12:00:00Z", "sources" => [article, interview, public_video] }
  end
  let(:store) do
    Class.new do
      attr_reader :catalog

      def initialize(catalog)
        @catalog = catalog
      end

      def update
        updated, result = yield(@catalog)
        @catalog = updated if updated
        result
      end
    end.new(catalog)
  end

  it "records the standing first-party article permission without approving interviews or public videos" do
    result = described_class.authorize_public_articles(
      expected_snapshot_id: "snapshot-before", store: store, authorized_at: Time.utc(2026, 11, 18, 12)
    )

    expect(result).to have_attributes(status: "authorized", authorized_count: 1)
    authorized, held_interview, held_video = store.catalog.fetch("sources")
    expect(authorized).to include(
      "eligibility" => "approved", "rights" => "cleared", "consent" => "not_applicable",
      "approved_by" => "mike_hall_user_direction",
      "approval_policy_ids" => [described_class::POLICY_ID]
    )
    expect(authorized).not_to have_key("reviewed_by")
    expect(held_interview.fetch("eligibility")).to eq("candidate")
    expect(held_video.fetch("eligibility")).to eq("candidate")
    expect(result.snapshot_id).to eq(EpisodeSourceCatalogSnapshot.id(store.catalog.fetch("sources")))
  end

  it "does not apply authorization to an external URL or stale catalog snapshot" do
    external = article.merge("canonical_url" => "https://example.com/2020/01/02/example/")
    external_store = store.class.new(catalog.merge("sources" => [external]))

    stale = described_class.authorize_public_articles(expected_snapshot_id: "old-snapshot", store: external_store)
    current = described_class.authorize_public_articles(expected_snapshot_id: "snapshot-before", store: external_store)

    expect(stale.error_code).to eq("stale_catalog_snapshot")
    expect(current.status).to eq("no_changes")
    expect(external_store.catalog.fetch("sources").first.fetch("eligibility")).to eq("candidate")
  end
end
