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

  it "requests cancellation and honors it before any upload session exists" do
    target = MediaTarget.create!(slug: "cancel-active", series_name: "Active fixture", playlist_id: "PLActive")
    asset = MediaAsset.create!(media_target: target, filename: "active.mp4", status: :publishing)
    asset.cancel_by_operator!
    expect(asset.reload).to be_publishing
    expect(asset.cancel_requested_at).to be_present
    expect(asset.honor_cancellation!).to be(true)
    expect(asset.reload).to be_canceled
    asset.restore_by_operator!
    expect(asset.reload).to be_enriched
  end
  it "holds a cancellation after upload without deleting its remote identity" do
    target = MediaTarget.create!(slug: "cancel-remote", series_name: "Remote fixture", playlist_id: "PLRemote")
    asset = MediaAsset.create!(media_target: target, filename: "remote.mp4", status: :publishing)
    asset.cancel_by_operator!
    asset.update!(video_id: "existing-video", status: :uploaded)
    expect(asset.honor_cancellation!).to be(true)
    expect(asset.reload).to be_blocked
    expect(asset.video_id).to eq("existing-video")
    expect(asset.cancel_requested_at).to be_present
    expect(asset.media_asset_events.where(event_type: "cancel_reconciliation_required")).to exist
    expect { asset.complete_cancel_after_remote_upload!(source: "spec") }.not_to have_enqueued_job(PublishMediaAssetJob)
    expect(asset.reload).to be_canceled
    expect(asset.video_id).to eq("existing-video")
    expect(asset.media_asset_events.where(event_type: "asset_canceled_after_upload")).to exist
    asset.restore_by_operator!(source: "spec")
    expect(asset.reload).to be_enriched
    expect(asset.video_id).to eq("existing-video")
  end

  it "requires reconciliation before a repeated cancel can close an ambiguous session" do
    target = MediaTarget.create!(slug: "cancel-session", series_name: "Session fixture", playlist_id: "PLSession")
    asset = MediaAsset.create!(media_target: target, filename: "session.mp4", status: :publishing,
      youtube_upload_session_url: "https://example.invalid/session")
    asset.cancel_by_operator!
    asset.honor_cancellation!

    expect(asset.reload).to be_blocked
    expect { asset.cancel_by_operator!(checkpoint: true) }.to raise_error(ArgumentError, /reconciliation/)
    expect(asset.reload.cancel_requested_at).to be_present
    expect(asset.youtube_upload_session_url).to eq("https://example.invalid/session")
  end
end
