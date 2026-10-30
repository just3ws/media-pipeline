# frozen_string_literal: true

require "rails_helper"

RSpec.describe VideoTitleGenerator do
  let(:recorded_at) { Time.zone.parse("2026-10-24 11:33:06") }

  it "formats a distinct topic, series, and recording date under YouTube's title limit" do
    title = described_class.generate(
      series_name: "Ramblin' & Amblin'",
      recorded_at: recorded_at,
      topic: "Practical Software Craftsmanship"
    )

    expect(title).to eq("Practical Software Craftsmanship | Ramblin' & Amblin' | Oct 24, 2026")
    expect(title.length).to be <= described_class::MAX_TITLE_LENGTH
    expect(title).not_to include("\u2014")
  end

  it "clips long topics at word boundaries without exceeding YouTube's limit" do
    title = described_class.generate(
      series_name: "Ramblin' & Amblin'",
      recorded_at: recorded_at,
      topic: ("careful system design " * 20)
    )

    expect(title.length).to be <= described_class::MAX_TITLE_LENGTH
    expect(title).to end_with(" | Ramblin' & Amblin' | Oct 24, 2026")
    expect(title).not_to end_with("careful")
  end

  it "identifies generated legacy and canonical title formats" do
    expect(described_class.generated_title?("Ramblin' & Amblin' (2026-10-24): Topic", series_name: "Ramblin' & Amblin'")).to be true
    expect(described_class.generated_title?("Topic | Ramblin' & Amblin' | Oct 24, 2026", series_name: "Ramblin' & Amblin'")).to be true
    expect(described_class.generated_title?("A human title", series_name: "Ramblin' & Amblin'")).to be false
  end

  it "distinguishes the current canonical format from the legacy format" do
    expect(described_class.canonical_title?("A grounded topic | Ramblin' & Amblin' | Oct 24, 2026", series_name: "Ramblin' & Amblin'")).to be true
    expect(described_class.canonical_title?("Ramblin' & Amblin' (2026-10-24): Topic", series_name: "Ramblin' & Amblin'")).to be false
  end
end
