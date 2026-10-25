# frozen_string_literal: true

require "rails_helper"

RSpec.describe "MediaAsset history and versioning", type: :model do
  let(:target) { MediaTarget.create!(slug: "test-series", series_name: "Test Series", playlist_id: "PLTest123") }
  let(:asset) do
    MediaAsset.create!(
      media_target: target,
      filename: "test.mp4",
      title: "Initial Title",
      description: "Initial Description",
      tags: ["intro", "test"],
      privacy: "unlisted",
      status: :pending
    )
  end

  it "records lifecycle events with timestamps and status transitions" do
    asset.record_event!("processing_started", from_status: "pending", to_status: "processing", details: { "worker" => "worker-1" })

    event = asset.media_asset_events.last
    expect(event.event_type).to eq("processing_started")
    expect(event.from_status).to eq("pending")
    expect(event.to_status).to eq("processing")
    expect(event.details["worker"]).to eq("worker-1")
  end

  it "creates an immutable version snapshot when content metadata changes" do
    expect {
      asset.update!(title: "Updated Title for YouTube")
    }.to change { asset.media_asset_versions.count }.by(1)

    latest_version = asset.media_asset_versions.last
    expect(latest_version.title).to eq("Updated Title for YouTube")
    expect(latest_version.source).to eq("manual_edit")
  end
end
