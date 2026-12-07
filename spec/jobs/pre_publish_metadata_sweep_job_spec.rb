# frozen_string_literal: true

require "rails_helper"

RSpec.describe PrePublishMetadataSweepJob do
  it "normalizes generic Phalanx Duel episode titles and em dashes before publication" do
    target = MediaTarget.find_or_create_by!(slug: "phalanx-duel") do |t|
      t.series_name = "Phalanx Duel"
      t.playlist_id = "PLKPAHha6I990"
      t.channel_handle = "just3ws-mike"
    end
    asset = MediaAsset.create!(
      media_target: target,
      filename: "ep-24-suit-spades-blade.mp4",
      title: "Phalanx duel gameplay mechanics | Phalanx Duel | Dec 6, 2026",
      description: "Phalanx Duel \u2014 Rules overview",
      status: :blocked
    )

    swept = described_class.new.perform
    asset.reload

    expect(swept).to eq(1)
    expect(asset.title).to eq("Phalanx Duel Ep 24: Suit Spades Blade")
    expect(asset.description).to eq("Phalanx Duel - Rules overview")
    expect(asset.media_asset_events.where(event_type: "metadata_swept_pre_publish")).to exist

    other = MediaAsset.create!(
      media_target: target,
      filename: "ep-35-classic-face-cards-hierarchy.mp4",
      title: "Queen destroys jack in phalanx duel | Phalanx Duel | Dec 6, 2026",
      description: "Phalanx Duel",
      status: :blocked
    )
    expect(described_class.new.perform).to eq(1)
    expect(other.reload.title).to eq("Queen destroys jack in Phalanx Duel | Phalanx Duel | Dec 6, 2026")

    book = MediaAsset.create!(
      media_target: target,
      filename: "just-read-the-book.mp4",
      title: "Mike sees code complete as foundational | Ramblin' & Amblin' | Dec 5, 2026",
      description: "Code Complete",
      status: :blocked
    )
    expect(described_class.new.perform).to eq(1)
    expect(book.reload.title).to eq("Mike sees Code Complete as foundational | Ramblin' & Amblin' | Dec 5, 2026")
  end
end
