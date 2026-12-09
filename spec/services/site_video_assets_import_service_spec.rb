# frozen_string_literal: true

require "rails_helper"
require "tmpdir"

RSpec.describe SiteVideoAssetsImportService do
  let(:target) { MediaTarget.create!(slug: "the-sound-above", series_name: "The Sound Above", playlist_id: "PL_TARGET") }
  let(:client) { instance_double(YoutubeClient) }

  def write_video_assets(dir, assets)
    path = File.join(dir, "video_assets.yml")
    File.write(path, { "assets" => assets }.to_yaml)
    path
  end

  it "previews diffs and estimated units in dry_run without mutating DB or YouTube" do
    asset = MediaAsset.create!(
      filename: "chad.mp4",
      file_path: "/tmp/chad.mp4",
      status: :processed,
      media_target: target,
      video_id: "abc12345678",
      title: "Old Title",
      description: "Old Desc"
    )
    YoutubeVideo.create!(
      video_id: "abc12345678",
      channel_id: "UC_OWNED",
      media_asset: asset,
      title: "Old Title",
      description: "Old Desc",
      privacy_status: "public",
      playlist_ids: []
    )

    Dir.mktmpdir do |dir|
      path = write_video_assets(dir, [
        {
          "title" => "New Title",
          "description" => "Fallback Desc",
          "recorded_at" => "2014-04-22",
          "platforms" => [
            {
              "platform" => "youtube",
              "url" => "https://www.youtube.com/watch?v=abc12345678",
              "title_on_platform" => "New Title",
              "description" => "New Desc",
              "playlist_id" => "PL_NEW"
            }
          ]
        }
      ])

      expect(client).not_to receive(:update_video)
      expect(client).not_to receive(:add_playlist_item)

      result = described_class.new(video_assets_path: path, client: client).call(dry_run: true, push_youtube: true)
      expect(result[:matched_assets]).to eq(1)
      expect(result[:db_updated]).to eq(0)
      expect(result[:estimated_units]).to eq(100)
      expect(asset.reload.title).to eq("Old Title")
    end
  end

  it "skips external-channel videos and pushes owned updates within quota reserve" do
    asset = MediaAsset.create!(
      filename: "owned.mp4",
      file_path: "/tmp/owned.mp4",
      status: :processed,
      media_target: target,
      video_id: "own12345678",
      title: "Old Title",
      description: "Old Desc"
    )
    YoutubeVideo.create!(
      video_id: "own12345678",
      channel_id: "UC_OWNED",
      media_asset: asset,
      title: "Old Title",
      description: "Old Desc",
      privacy_status: "public",
      playlist_ids: []
    )
    YoutubeVideo.create!(
      video_id: "ext12345678",
      channel_id: "UC_EXTERNAL",
      title: "External",
      description: "External",
      privacy_status: "public"
    )

    allow(YoutubeQuotaService).to receive(:remaining_units).and_return(5000)

    Dir.mktmpdir do |dir|
      path = write_video_assets(dir, [
        {
          "title" => "External",
          "description" => "External New",
          "platforms" => [{ "platform" => "youtube", "url" => "https://youtu.be/ext12345678", "title_on_platform" => "External" }]
        },
        {
          "title" => "Updated Title",
          "description" => "Updated Desc",
          "recorded_at" => "2014-04-22",
          "platforms" => [
            {
              "platform" => "youtube",
              "url" => "https://www.youtube.com/watch?v=own12345678",
              "title_on_platform" => "Updated Title",
              "description" => "Updated Desc",
              "playlist_id" => "PL_NEW"
            }
          ]
        }
      ])

      expect(client).to receive(:update_video).with(
        "own12345678",
        hash_including(
          "snippet" => hash_including("title" => "Updated Title", "description" => "Updated Desc"),
          "recordingDetails" => { "recordingDate" => "2014-04-22T00:00:00Z" }
        )
      ).and_return({ "id" => "own12345678" })
      expect(client).to receive(:add_playlist_item).with("PL_NEW", "own12345678").and_return(true)

      result = described_class.new(video_assets_path: path, client: client, min_quota_reserve: 500).call(
        dry_run: false,
        push_youtube: true
      )

      expect(result[:skipped_external]).to eq(1)
      expect(result[:db_updated]).to eq(1)
      expect(result[:youtube_updated]).to eq(1)
      expect(result[:playlists_added]).to eq(1)
      expect(asset.reload.title).to eq("Updated Title")
      expect(asset.recorded_at.to_date.to_s).to eq("2014-04-22")
    end
  end

  it "stops cleanly when remaining quota drops below min_quota_reserve" do
    YoutubeVideo.create!(
      video_id: "vid12345678",
      channel_id: "UC_OWNED",
      title: "Old",
      description: "Old",
      privacy_status: "public"
    )
    MediaAsset.create!(
      filename: "vid.mp4",
      file_path: "/tmp/vid.mp4",
      status: :processed,
      media_target: target,
      video_id: "vid12345678",
      title: "Old",
      description: "Old"
    )

    allow(YoutubeQuotaService).to receive(:remaining_units).and_return(100)

    Dir.mktmpdir do |dir|
      path = write_video_assets(dir, [
        {
          "title" => "New",
          "description" => "New",
          "platforms" => [{ "platform" => "youtube", "url" => "https://youtu.be/vid12345678", "title_on_platform" => "New" }]
        }
      ])

      expect(client).not_to receive(:update_video)
      result = described_class.new(video_assets_path: path, client: client, min_quota_reserve: 500).call(
        dry_run: false,
        push_youtube: true
      )
      expect(result[:quota_stopped]).to be true
      expect(result[:youtube_updated]).to eq(0)
    end
  end

  it "prioritizes highest view_count videos first and skips already-synced recordingDate on subsequent runs" do
    low = MediaAsset.create!(
      filename: "low.mp4", file_path: "/tmp/low.mp4", status: :processed, media_target: target,
      video_id: "low12345678", title: "Low", description: "Old"
    )
    high = MediaAsset.create!(
      filename: "high.mp4", file_path: "/tmp/high.mp4", status: :processed, media_target: target,
      video_id: "hig12345678", title: "High", description: "Old"
    )
    YoutubeVideo.create!(
      video_id: "low12345678", channel_id: "UC_OWNED", media_asset: low,
      title: "Low", description: "Old", privacy_status: "public", view_count: 10
    )
    YoutubeVideo.create!(
      video_id: "hig12345678", channel_id: "UC_OWNED", media_asset: high,
      title: "High", description: "Old", privacy_status: "public", view_count: 5000
    )

    allow(YoutubeQuotaService).to receive(:remaining_units).and_return(5000)

    Dir.mktmpdir do |dir|
      path = write_video_assets(dir, [
        {
          "title" => "Low", "description" => "New Low", "recorded_at" => "2014-04-22",
          "platforms" => [{ "platform" => "youtube", "url" => "https://youtu.be/low12345678", "title_on_platform" => "Low", "description" => "New Low" }]
        },
        {
          "title" => "High", "description" => "New High", "recorded_at" => "2014-04-23",
          "platforms" => [{ "platform" => "youtube", "url" => "https://youtu.be/hig12345678", "title_on_platform" => "High", "description" => "New High" }]
        }
      ])

      expect(client).to receive(:update_video).with(
        "hig12345678",
        hash_including("recordingDetails" => { "recordingDate" => "2014-04-23T00:00:00Z" })
      ).once.and_return({ "id" => "hig12345678" })

      day1 = described_class.new(video_assets_path: path, client: client, min_quota_reserve: 500).call(
        dry_run: false, push_youtube: true, include_recording_details: true, batch_limit: 1
      )
      expect(day1[:youtube_updated]).to eq(1)
      expect(day1[:remaining_videos]).to eq(1)

      expect(client).to receive(:update_video).with(
        "low12345678",
        hash_including("recordingDetails" => { "recordingDate" => "2014-04-22T00:00:00Z" })
      ).once.and_return({ "id" => "low12345678" })

      day2 = described_class.new(video_assets_path: path, client: client, min_quota_reserve: 500).call(
        dry_run: false, push_youtube: true, include_recording_details: true, batch_limit: 1
      )
      expect(day2[:youtube_updated]).to eq(1)
      expect(day2[:remaining_videos]).to eq(0)

      day3 = described_class.new(video_assets_path: path, client: client, min_quota_reserve: 500).call(
        dry_run: false, push_youtube: true, include_recording_details: true
      )
      expect(day3[:pending_videos]).to eq(0)
      expect(day3[:youtube_updated]).to eq(0)
    end
  end
end
