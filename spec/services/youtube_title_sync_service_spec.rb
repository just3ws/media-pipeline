# frozen_string_literal: true

require "rails_helper"

RSpec.describe YoutubeTitleSyncService do
  let(:target) { MediaTarget.create!(slug: "errata", series_name: "Errata", channel_handle: "@just3ws-mike", playlist_id: "PL123") }
  let(:asset) { MediaAsset.create!(media_target: target, filename: "recording.mp4", status: :processed,
    title: "A clear title", video_id: "youtube12345") }
  let(:client) { instance_double(YoutubeClient) }

  it "updates only the remote snippet title while preserving the rest of the snippet" do
    remote = { "id" => asset.video_id, "snippet" => { "title" => "Old", "description" => "Keep", "tags" => ["tag"],
      "categoryId" => "28", "defaultLanguage" => "en", "customUrl" => "ignored" }, "status" => { "privacyStatus" => "private" } }
    expect(client).to receive(:update_video) do |video_id, payload|
      expect(video_id).to eq(asset.video_id)
      expect(payload).to eq("snippet" => {
        "title" => "A clear title", "description" => "Keep", "tags" => ["tag"], "categoryId" => "28", "defaultLanguage" => "en"
      })
    end

    expect(described_class.new.sync!(asset, client: client, remote_video: remote, source: "spec")).to eq(:updated)
    expect(asset.media_asset_events.where(event_type: "youtube_title_synced")).to exist
  end

  it "leaves titles requiring human review untouched" do
    asset.update!(sidecar_data: { "title_review" => { "status" => "review_required" } })
    expect(client).not_to receive(:get_video)
    expect(client).not_to receive(:update_video)

    expect(described_class.new.sync!(asset, client: client, source: "spec")).to eq(:review_required)
  end

  it "reports already synchronized titles without writing" do
    expect(client).not_to receive(:update_video)
    expect(described_class.new.sync!(asset, client: client,
      remote_video: { "snippet" => { "title" => asset.title } }, source: "spec")).to eq(:already_in_sync)
  end

  it "syncs description and tags when sidecar sync_metadata is enabled" do
    asset.update!(
      description: "Updated Studio Workbench description",
      tags: %w[studio workbench],
      sidecar_data: { "sync_metadata" => true }
    )
    remote = { "id" => asset.video_id, "snippet" => { "title" => asset.title, "description" => "Old", "tags" => ["old"], "categoryId" => "28" } }
    expect(client).to receive(:update_video).with(asset.video_id, {
      "snippet" => {
        "title" => asset.title,
        "description" => "Updated Studio Workbench description",
        "tags" => %w[studio workbench],
        "categoryId" => "28"
      }
    })

    expect(described_class.new.sync!(asset, client: client, remote_video: remote, source: "spec")).to eq(:updated)
  end
end
