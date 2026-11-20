# frozen_string_literal: true

require "rails_helper"

RSpec.describe EpisodePipelineHandoffService do
  it "rejects invalid article slugs before reading bundle state" do
    bundle_review = double("bundle_review")
    expect(bundle_review).not_to receive(:verified_bundle)
    service = described_class.new(bundle_review: bundle_review)

    result = service.stage(bundle_id: "render-#{"a" * 24}", expected_bundle_sha256: "b" * 64, article_slug: "../private")

    expect(result).to have_attributes(status: "held", error_codes: ["invalid_article_slug"])
  end
end
