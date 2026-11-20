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

  it "formats Vinyl Liner Notes descriptions with sources, PD samples, voices, provenance, and Shorts hashtags" do
    service = described_class.new
    package = {
      "episode_id" => "episode-1234",
      "release" => { "ai_disclosure" => "AI-created <perspective> from public archives." },
      "provenance" => { "draw_seed" => "seed-42" }
    }
    manifest = { "render_format" => "short", "bundle_id" => "render-abcd" }
    sources = [{ "url" => "https://www.just3ws.com/2009/db4o/", "locator" => "passage-2" }]
    pd_assets = [
      { "asset_id" => "nasa-apollo7", "title" => "Apollo 7 Mission Control", "creator" => "NASA",
        "license" => "PD-USGov", "source_url" => "https://images-assets.nasa.gov/image/S68-49301/S68-49301~medium.jpg" }
    ]
    voices = ["macos:Zoe (Premium)", "macos:Daniel (English (UK))"]

    description = service.send(
      :build_liner_notes_description,
      package: package, manifest: manifest,
      article_url: "https://www.just3ws.com/ai/series/ramblin-aimblin/db4o/",
      public_sources: sources, public_domain_assets: pd_assets, voice_attributions: voices
    )

    expect(description).to include("AI-created (perspective) from public archives.")
    expect(description).not_to include("<", ">")
    expect(description).to include("ARCHIVE SOURCES:\n- https://www.just3ws.com/2009/db4o/ (passage-2)")
    expect(description).to include("PUBLIC DOMAIN / CC0 SAMPLES:\n- Apollo 7 Mission Control | NASA | PD-USGov")
    expect(description).to include("VOICES ON THIS TRACK:\n- macos:Zoe (Premium)\n- macos:Daniel (English (UK))")
    expect(description).to include("AI 8-Ball Seed: seed-42")
    expect(description).to include("#Shorts #RamblinAndAImblin")
    expect(description.length).to be <= described_class::MAX_DESCRIPTION_CHARS
  end
end
