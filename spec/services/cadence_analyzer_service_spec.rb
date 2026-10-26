# frozen_string_literal: true

require "rails_helper"

RSpec.describe CadenceAnalyzerService do
  let(:target) do
    MediaTarget.create!(
      slug: "ramblin-amblin",
      series_name: "Ramblin' & Amblin'",
      playlist_id: "PLNtb969T2-l0"
    )
  end

  it "computes speaking tempo WPM, sentiment polarity, and primary domain from transcript" do
    asset = MediaAsset.create!(
      media_target: target,
      filename: "VID_20261026_093000.mp4",
      status: "processed",
      duration_seconds: 60.0,
      transcript_text: "Today is a great morning to explore clean architecture, solid design, and software craft at SCMC. We enjoy building helpful katas and clean testing loops."
    )

    profile = described_class.analyze_asset(asset)
    expect(profile).not_to be_nil
    expect(profile[:word_count]).to be > 20
    expect(profile[:wpm]).to be > 20.0
    expect(profile.dig(:sentiment, :tone)).to eq("optimistic_constructive")
    expect(profile[:top_domain]).to eq("craftsmanship")
  end

  it "aggregates cohort summary across transcribed assets" do
    MediaAsset.create!(
      media_target: target,
      filename: "VID_20261026_100000.mp4",
      status: "processed",
      duration_seconds: 120.0,
      transcript_text: "Reflecting on distributed queue tracing, otel metrics, and streaming concurrency."
    )

    summary = described_class.cohort_summary
    expect(summary[:total_assets]).to be >= 1
    expect(summary[:total_words]).to be > 5
    expect(summary[:average_wpm]).to be > 0
  end
end
