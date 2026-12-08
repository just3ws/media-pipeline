# frozen_string_literal: true

require "rails_helper"

RSpec.describe YoutubeMetadataDriftBatchJob do
  let(:target) do
    MediaTarget.find_or_create_by!(slug: "the-sound-above") do |t|
      t.series_name = "The Sound Above"
      t.playlist_id = "PLVcmLmfz2uyA"
      t.channel_handle = "just3ws-mike"
    end
  end

  it "prioritizes newest videos first, respects batch_limit, and stops before starving quota" do
    old_asset = MediaAsset.create!(media_target: target, filename: "old.mp4", title: "Old Updated", description: "Desc", status: :processed, video_id: "vid_old_0001")
    new_asset = MediaAsset.create!(media_target: target, filename: "new.mp4", title: "New Updated", description: "Desc", status: :processed, video_id: "vid_new_0001")

    YoutubeVideo.create!(
      video_id: "vid_old_0001", title: "Old Stale", description: "Desc", privacy_status: "public",
      published_at: 10.days.ago, media_asset: old_asset
    )
    YoutubeVideo.create!(
      video_id: "vid_new_0001", title: "New Stale", description: "Desc", privacy_status: "public",
      published_at: 1.day.ago, media_asset: new_asset
    )

    allow(YoutubeQuotaService).to receive(:remaining_units).and_return(5_000)
    synced_ids = []
    client = instance_double(YoutubeClient)
    allow(client).to receive(:update_video) do |video_id, _payload|
      synced_ids << video_id
      { "id" => video_id }
    end

    result = described_class.new.perform(batch_limit: 1, min_quota_reserve: 3_000, client: client)

    expect(result).to eq({ updated: 1, errors: 0, skipped_quota: false })
    expect(synced_ids).to eq(["vid_new_0001"])
  end

  it "skips the batch when remaining quota is below reserve" do
    allow(YoutubeQuotaService).to receive(:remaining_units).and_return(2_500)
    client = instance_double(YoutubeClient)

    result = described_class.new.perform(batch_limit: 20, min_quota_reserve: 3_000, client: client)

    expect(result).to eq({ updated: 0, errors: 0, skipped_quota: true })
  end

  it "skips non-owned channel videos so it avoids 403 errors" do
    owned_asset = MediaAsset.create!(media_target: target, filename: "owned.mp4", title: "Owned Updated", description: "Desc", status: :processed, video_id: "vid_own_0001")
    owned_asset_2 = MediaAsset.create!(media_target: target, filename: "owned2.mp4", title: "Owned2", description: "Desc", status: :processed, video_id: "vid_own_0002")
    foreign_asset = MediaAsset.create!(media_target: target, filename: "foreign.mp4", title: "Foreign Updated", description: "Desc", status: :processed, video_id: "vid_ext_0001")

    YoutubeVideo.create!(
      video_id: "vid_own_0001", channel_id: "UC_OWNED", title: "Owned Stale", description: "Desc", privacy_status: "public",
      published_at: 2.days.ago, media_asset: owned_asset
    )
    YoutubeVideo.create!(
      video_id: "vid_own_0002", channel_id: "UC_OWNED", title: "Owned2", description: "Desc", privacy_status: "public",
      published_at: 3.days.ago, media_asset: owned_asset_2
    )
    YoutubeVideo.create!(
      video_id: "vid_ext_0001", channel_id: "UC_FOREIGN", title: "Foreign Stale", description: "Desc", privacy_status: "public",
      published_at: 1.day.ago, media_asset: foreign_asset
    )

    allow(YoutubeQuotaService).to receive(:remaining_units).and_return(5_000)
    synced_ids = []
    client = instance_double(YoutubeClient)
    allow(client).to receive(:update_video) do |video_id, _payload|
      synced_ids << video_id
      { "id" => video_id }
    end

    result = described_class.new.perform(batch_limit: 20, min_quota_reserve: 3_000, client: client)

    expect(result).to eq({ updated: 1, errors: 0, skipped_quota: false })
    expect(synced_ids).to eq(["vid_own_0001"])
  end
end
