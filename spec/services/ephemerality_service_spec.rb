# frozen_string_literal: true

require "rails_helper"

RSpec.describe EphemeralityService do
  let(:target) do
    MediaTarget.create!(
      slug: "test-series",
      series_name: "Test Series",
      playlist_id: "PLseries",
      vault_playlist_id: "PLvault",
      ephemerality_enabled: true
    )
  end

  let(:client) { instance_double(YoutubeClient) }

  before do
    allow(client).to receive(:set_video_privacy)
    allow(client).to receive(:add_playlist_item)
    allow(client).to receive(:delete_playlist_item)
  end

  it "keeps the newest carry_tail_count assets public and vaults older ones" do
    now = Time.now
    playlist_items = [
      {
        "id" => "item_1",
        "contentDetails" => { "videoId" => "yt_1", "videoPublishedAt" => (now - 1.hour).iso8601 }
      },
      {
        "id" => "item_2",
        "contentDetails" => { "videoId" => "yt_2", "videoPublishedAt" => (now - 2.hours).iso8601 }
      },
      {
        "id" => "item_3",
        "contentDetails" => { "videoId" => "yt_3", "videoPublishedAt" => (now - 16.days).iso8601 }
      }
    ]

    allow(client).to receive(:get_playlist_items).with("PLseries").and_return(playlist_items)

    expect(client).to receive(:set_video_privacy).with("yt_1", "public")
    expect(client).to receive(:set_video_privacy).with("yt_2", "public")
    expect(client).to receive(:add_playlist_item).with("PLvault", "yt_3")
    expect(client).to receive(:delete_playlist_item).with("item_3")
    expect(client).to receive(:set_video_privacy).with("yt_3", "private")

    described_class.reconcile!(target, client: client)
  end

  it "exempts evergreen assets from retirement without consuming a carry_tail_count slot" do
    now = Time.now
    evergreen_asset = MediaAsset.create!(editorial_review_required: false,
      media_target: target,
      filename: "VID_ancient_pinned.mp4",
      video_id: "yt_evergreen",
      status: "processed",
      evergreen: true,
      evergreen_requested: true,
      privacy: "public"
    )
    old_unpinned_asset = MediaAsset.create!(editorial_review_required: false,
      media_target: target,
      filename: "VID_old_unpinned.mp4",
      video_id: "yt_old",
      status: "processed",
      evergreen: false,
      privacy: "public"
    )

    playlist_items = [
      {
        "id" => "item_new1",
        "contentDetails" => { "videoId" => "yt_new1", "videoPublishedAt" => (now - 1.hour).iso8601 }
      },
      {
        "id" => "item_new2",
        "contentDetails" => { "videoId" => "yt_new2", "videoPublishedAt" => (now - 2.hours).iso8601 }
      },
      {
        "id" => "item_old",
        "contentDetails" => { "videoId" => "yt_old", "videoPublishedAt" => (now - 20.days).iso8601 }
      },
      {
        "id" => "item_evergreen",
        "contentDetails" => { "videoId" => "yt_evergreen", "videoPublishedAt" => (now - 30.days).iso8601 }
      }
    ]

    allow(client).to receive(:get_playlist_items).with("PLseries").and_return(playlist_items)

    # Newest 2 stay public AND evergreen stays public (3 total active, 1 retired)
    expect(client).to receive(:set_video_privacy).with("yt_new1", "public")
    expect(client).to receive(:set_video_privacy).with("yt_new2", "public")
    expect(client).to receive(:set_video_privacy).with("yt_evergreen", "public")
    expect(client).not_to receive(:delete_playlist_item).with("item_evergreen")

    expect(client).to receive(:add_playlist_item).with("PLvault", "yt_old")
    expect(client).to receive(:delete_playlist_item).with("item_old")
    expect(client).to receive(:set_video_privacy).with("yt_old", "private")

    described_class.reconcile!(target, client: client, now: now)

    expect(evergreen_asset.reload.privacy).to eq("public")
    expect(old_unpinned_asset.reload.privacy).to eq("private")
  end

  it "restores an evergreen asset to the active playlist if it was previously retired" do
    evergreen_asset = MediaAsset.create!(editorial_review_required: false,
      media_target: target,
      filename: "VID_restored_evergreen.mp4",
      video_id: "yt_restored",
      status: "processed",
      evergreen: true,
      evergreen_requested: true,
      privacy: "private"
    )

    allow(client).to receive(:get_playlist_items).with("PLseries").and_return([])
    expect(client).to receive(:add_playlist_item).with("PLseries", "yt_restored")
    expect(client).to receive(:set_video_privacy).with("yt_restored", "public")

    described_class.reconcile!(target, client: client)
    expect(evergreen_asset.reload.privacy).to eq("public")
    expect(evergreen_asset.youtube_playlist_id).to eq("PLseries")
  end

  it "removes duplicate playlistItem entries for the same video_id during reconciliation" do
    now = Time.now
    playlist_items = [
      {
        "id" => "item_first",
        "contentDetails" => { "videoId" => "yt_dup", "videoPublishedAt" => (now - 1.hour).iso8601 }
      },
      {
        "id" => "item_second_dup",
        "contentDetails" => { "videoId" => "yt_dup", "videoPublishedAt" => (now - 1.hour).iso8601 }
      }
    ]

    allow(client).to receive(:get_playlist_items).with("PLseries").and_return(playlist_items)
    expect(client).to receive(:delete_playlist_item).with("item_second_dup")
    expect(client).to receive(:set_video_privacy).with("yt_dup", "public").once

    described_class.reconcile!(target, client: client, now: now)
  end

  it "skips reconciliation if target has ephemerality disabled" do
    target.update!(ephemerality_enabled: false)
    expect(client).not_to receive(:get_playlist_items)
    described_class.reconcile!(target, client: client)
  end

  it "defers retirement and marks evergreen_candidate when an older asset has engagement" do
    now = Time.now
    asset = MediaAsset.create!(
      media_target: target,
      filename: "hit_short.mov",
      file_path: "/tmp/hit_short.mov",
      title: "Hubbard L Short",
      video_id: "yt_hit",
      status: :processed,
      privacy: "public"
    )
    YoutubeVideo.create!(
      video_id: "yt_hit",
      media_asset: asset,
      title: "Hubbard L Short",
      view_count: 326,
      like_count: 2,
      duration_seconds: 30,
      privacy_status: "public"
    )

    playlist_items = [
      { "id" => "item_hit", "contentDetails" => { "videoId" => "yt_hit", "videoPublishedAt" => (now - 16.days).iso8601 } }
    ]

    allow(client).to receive(:get_playlist_items).with("PLseries").and_return(playlist_items)
    expect(client).not_to receive(:add_playlist_item).with("PLvault", "yt_hit")
    expect(client).to receive(:set_video_privacy).with("yt_hit", "public")

    described_class.reconcile!(target, client: client, now: now)

    expect(asset.reload.evergreen_candidate?).to be(true)
    expect(asset.privacy).to eq("public")
    expect(asset.media_asset_events.where(event_type: "ephemerality_retirement_deferred").count).to eq(1)
  end
end
