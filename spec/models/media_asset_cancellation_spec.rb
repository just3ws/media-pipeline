# frozen_string_literal: true

require "rails_helper"

RSpec.describe MediaAsset, "operator cancellation" do
  it "preserves source and history, skips queued work, and restores the prior hold" do
    target = MediaTarget.create!(slug: "cancel-fixture", series_name: "Cancellation fixture", playlist_id: "PLCancel")
    asset = MediaAsset.create!(media_target: target, filename: "throwaway.mp4", file_path: "/unopened/cloud/master.mp4", status: :blocked)
    asset.cancel_by_operator!(source: "spec")
    expect(asset.reload).to be_canceled
    expect(asset.file_path).to eq("/unopened/cloud/master.mp4")
    expect(asset.media_asset_events.where(event_type: "asset_canceled")).to exist
    expect { asset.restore_to_pending! }.to raise_error(ArgumentError)
    expect(PublishMediaAssetJob.new.perform(asset.id)).to be_nil
    expect(HydrateMediaAssetJob.new.perform(asset.id)).to be_nil
    asset.restore_by_operator!(source: "spec")
    expect(asset.reload).to be_blocked
    expect(asset.media_asset_events.where(event_type: "asset_restored")).to exist
  end

  it "refuses to overwrite active upload state" do
    target = MediaTarget.create!(slug: "cancel-active", series_name: "Active fixture", playlist_id: "PLActive")
    asset = MediaAsset.create!(media_target: target, filename: "active.mp4", status: :publishing)
    expect { asset.cancel_by_operator! }.to raise_error(ArgumentError)
    expect(asset.reload).to be_publishing
  end
end
