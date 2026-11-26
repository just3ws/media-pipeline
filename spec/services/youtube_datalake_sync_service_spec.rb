# frozen_string_literal: true

require "rails_helper"

RSpec.describe YoutubeDatalakeSyncService do
  let!(:target) do
    MediaTarget.create!(
      slug: "datalake-test-series",
      series_name: "Datalake Test Series",
      channel_handle: "@just3ws-mike",
      playlist_id: "PL_DL_TEST",
      default_privacy: "public"
    )
  end

  let!(:asset) do
    MediaAsset.create!(
      media_target: target,
      filename: "ep-01-datalake.mp4",
      title: "Local Title",
      description: "Local description",
      privacy: "public",
      status: "processed",
      video_id: "dLTestVid01",
      youtube_playlist_id: "PL_DL_TEST"
    )
  end

  describe ".sync!" do
    it "skips when quota is below min_reserve" do
      allow(YoutubeQuotaService).to receive(:in_cooldown?).and_return(false)
      allow(YoutubeQuotaService).to receive(:remaining_units).and_return(25)

      result = described_class.sync!(min_reserve: 100)
      expect(result[:status]).to eq("skipped_quota")
      expect(result[:videos_synced]).to eq(0)
    end

    it "syncs playlists, videos, and daily snapshots and detects drift against local assets" do
      allow(YoutubeQuotaService).to receive(:in_cooldown?).and_return(false)
      allow(YoutubeQuotaService).to receive(:remaining_units).and_return(5_000)

      client = instance_double(YoutubeClient)
      allow(client).to receive(:get_playlists).and_return([
        {
          "id" => "PL_DL_TEST",
          "etag" => "etag-pl-1",
          "snippet" => { "title" => "Datalake Test Series", "description" => "Playlist desc" },
          "status" => { "privacyStatus" => "public" }
        }
      ])
      allow(client).to receive(:get_playlist_items).with("PL_DL_TEST", force_refresh: true).and_return([
        { "contentDetails" => { "videoId" => "dLTestVid01" } },
        { "contentDetails" => { "videoId" => "orphanVid02" } }
      ])
      allow(client).to receive(:get_videos).with(array_including("dLTestVid01", "orphanVid02"), force_refresh: true).and_return([
        {
          "id" => "dLTestVid01",
          "etag" => "etag-v1",
          "snippet" => {
            "channelId" => "UC_TEST",
            "title" => "Remote Changed Title",
            "description" => "Local description",
            "tags" => %w[ruby youtube],
            "categoryId" => "28",
            "defaultAudioLanguage" => "en-US",
            "publishedAt" => "2026-11-26T12:00:00Z"
          },
          "status" => { "privacyStatus" => "public", "uploadStatus" => "processed" },
          "contentDetails" => { "duration" => "PT3M15S" },
          "statistics" => { "viewCount" => "42", "likeCount" => "7", "commentCount" => "2" }
        },
        {
          "id" => "orphanVid02",
          "snippet" => { "title" => "Legacy Manual Upload" },
          "status" => { "privacyStatus" => "unlisted" },
          "contentDetails" => { "duration" => "PT1H2M3S" },
          "statistics" => { "viewCount" => "10", "likeCount" => "1", "commentCount" => "0" }
        }
      ])

      result = described_class.sync!(client: client)
      expect(result[:status]).to eq("synced")
      expect(result[:playlists_synced]).to eq(1)
      expect(result[:videos_synced]).to eq(2)
      expect(result[:snapshots_recorded]).to eq(2)

      yt_linked = YoutubeVideo.find_by!(video_id: "dLTestVid01")
      expect(yt_linked.media_asset_id).to eq(asset.id)
      expect(yt_linked.duration_seconds).to eq(195)
      expect(yt_linked.view_count).to eq(42)
      expect(yt_linked.playlist_ids).to eq(["PL_DL_TEST"])
      expect(yt_linked.drift_against_asset).to eq(["title"])
      expect(yt_linked.snapshots.count).to eq(1)

      yt_orphan = YoutubeVideo.find_by!(video_id: "orphanVid02")
      expect(yt_orphan.media_asset_id).to be_nil
      expect(yt_orphan.duration_seconds).to eq(3723)

      playlist = YoutubePlaylist.find_by!(playlist_id: "PL_DL_TEST")
      expect(playlist.media_target_id).to eq(target.id)
      expect(playlist.video_ids).to eq(%w[dLTestVid01 orphanVid02])
    end
  end

  describe ".seed_from_catalog!" do
    it "seeds youtube_videos from local MediaAsset records at 0 API cost" do
      res = described_class.seed_from_catalog!
      expect(res[:seeded]).to eq(1)
      yt = YoutubeVideo.find_by!(video_id: "dLTestVid01")
      expect(yt.media_asset_id).to eq(asset.id)
      expect(yt.title).to eq("Local Title")
    end
  end

  describe ".record_playlist_membership!" do
    it "updates playlist and video membership lists on write-through" do
      described_class.seed_from_catalog!
      described_class.record_playlist_membership!("PL_NEW_1", "dLTestVid01", action: :add)

      pl = YoutubePlaylist.find_by!(playlist_id: "PL_NEW_1")
      expect(pl.video_ids).to include("dLTestVid01")
      expect(YoutubeVideo.find_by!(video_id: "dLTestVid01").playlist_ids).to include("PL_NEW_1")

      described_class.record_playlist_membership!("PL_NEW_1", "dLTestVid01", action: :remove)
      expect(pl.reload.video_ids).not_to include("dLTestVid01")
    end
  end
end
