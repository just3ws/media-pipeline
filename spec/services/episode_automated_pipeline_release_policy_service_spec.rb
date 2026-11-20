# frozen_string_literal: true

require "rails_helper"

RSpec.describe EpisodeAutomatedPipelineReleasePolicyService do
  let(:service) { described_class.new }

  it "accepts only exact policy-bound release attestations" do
    release = {
      "policy_id" => described_class::POLICY_ID, "package_id" => "episode-#{"a" * 24}",
      "package_sha256" => "b" * 64, "render_bundle_id" => "render-#{"c" * 24}",
      "render_bundle_sha256" => "d" * 64, "media_review_sha256" => "e" * 64,
      "captions_sha256" => "f" * 64, "article_slug" => "hall-pass", "article_url" => "https://www.just3ws.com/ai/series/ramblin-aimblin/hall-pass/"
    }
    expect(service.send(:valid_release_record?, release)).to be(true)
    expect(service.send(:valid_release_record?, release.merge("policy_id" => "other-policy"))).to be(false)
  end

  it "limits article URLs to the canonical AI series route" do
    valid = "https://www.just3ws.com/ai/series/ramblin-aimblin/hall-pass/"
    expect(service.send(:valid_article_url?, valid, "hall-pass")).to be(true)
    expect(service.send(:valid_article_url?, "https://example.org/ai/series/ramblin-aimblin/hall-pass/", "hall-pass")).to be(false)
  end
end
