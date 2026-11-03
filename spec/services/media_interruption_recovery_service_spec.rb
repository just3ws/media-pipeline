# frozen_string_literal: true

require "rails_helper"

RSpec.describe MediaInterruptionRecoveryService do
  let(:target) { MediaTarget.create!(slug: "recover-fixture", series_name: "Recover", playlist_id: "PLRecover") }

  it "holds uncertain interrupted uploads without a resumable session" do
    asset = MediaAsset.create!(media_target: target, filename: "recover.mp4", status: :publishing)
    asset.record_event!("worker_interrupted")
    described_class.call(asset)
    expect(asset.reload).to be_blocked
    expect(asset.youtube_upload_session_url).to be_blank
    expect(asset.media_asset_events.where(event_type: "failed")).not_to exist
  end

  it "resumes an interrupted upload through its saved session" do
    asset = MediaAsset.create!(media_target: target, filename: "resume.mp4", status: :publishing,
      youtube_upload_session_url: "https://example.invalid/session")
    asset.record_event!("worker_interrupted")
    expect { described_class.call(asset) }.to have_enqueued_job(PublishMediaAssetJob).with(asset.id)
    expect(asset.reload).to be_publishing
    expect(asset.youtube_upload_session_url).to eq("https://example.invalid/session")
  end

  it "rehydrates interrupted enrichment without clearing its source" do
    asset = MediaAsset.create!(media_target: target, filename: "recover.mp4", file_path: "/cloud/original.mp4", status: :processing)
    asset.record_event!("worker_interrupted")
    expect { described_class.call(asset) }.to have_enqueued_job(HydrateMediaAssetJob).with(asset.id)
    expect(asset.reload.file_path).to eq("/cloud/original.mp4")
    expect(asset).to be_hydrating
  end

  it "rejects an active asset without interruption evidence" do
    asset = MediaAsset.create!(media_target: target, filename: "active.mp4", status: :processing)
    expect { described_class.call(asset) }.to raise_error(ArgumentError, /No interruption/)
  end
end
