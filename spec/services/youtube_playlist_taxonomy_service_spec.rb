# frozen_string_literal: true

require "rails_helper"

RSpec.describe YoutubePlaylistTaxonomyService do
  let!(:sound_above) do
    MediaTarget.create!(
      slug: "the-sound-above",
      series_name: "The Sound Above",
      playlist_id: "PLVcmLmfz2uyA",
      default_privacy: "public"
    )
  end

  let!(:marginalia) do
    MediaTarget.create!(
      slug: "marginalia",
      series_name: "UGtastic Marginalia",
      playlist_id: "PLCun5kLIQkSQ",
      default_privacy: "public"
    )
  end

  let!(:ramblin) do
    MediaTarget.create!(
      slug: "ramblin-amblin",
      series_name: "Ramblin' & Amblin'",
      playlist_id: "PLNtb969T2-l0",
      vault_playlist_id: "PLYCKmHMYvC7s",
      default_privacy: "public",
      ephemerality_enabled: true
    )
  end

  before do
    YoutubePlaylist.create!(
      playlist_id: "PLVcmLmfz2uyA",
      media_target: sound_above,
      title: "The Sound Above",
      privacy_status: "unlisted",
      item_count: 1,
      video_ids: ["saVid000001"],
      synced_at: Time.current
    )
    YoutubeVideo.create!(
      video_id: "saVid000001",
      title: "Episode 1",
      privacy_status: "unlisted",
      playlist_ids: ["PLVcmLmfz2uyA"],
      synced_at: Time.current
    )
    YoutubePlaylist.create!(
      playlist_id: "PLCun5kLIQkSQ",
      media_target: marginalia,
      title: "UGtastic Marginalia",
      description: "Outdated description",
      privacy_status: "public",
      item_count: 0,
      video_ids: [],
      synced_at: Time.current
    )
    YoutubePlaylist.create!(
      playlist_id: "PLgmTADxYKzzbnQuvvA35qqPwRKbie-vF1",
      title: "OpenTelemetry Watchlist",
      privacy_status: "private",
      item_count: 3,
      video_ids: [],
      synced_at: Time.current
    )
    YoutubePlaylist.create!(
      playlist_id: "PLgmTADxYKzzZItmN7yuhTCzzF3YC7kqGK",
      title: "RailsConf 2014 Interviews",
      privacy_status: "public",
      item_count: 16,
      video_ids: [],
      synced_at: Time.current
    )
  end

  it "classifies playlists into 3 tiers and surfaces description and privacy cleanup actions" do
    report = described_class.call

    expect(report[:api_units_used]).to eq(0)
    expect(report[:approval_required]).to be true

    front_door_ids = report.dig(:tiers, "public_front_door", :playlists).map { |p| p[:playlist_id] }
    archive_ids = report.dig(:tiers, "historical_archive", :playlists).map { |p| p[:playlist_id] }
    private_ids = report.dig(:tiers, "private_reference_watchlists", :playlists).map { |p| p[:playlist_id] }

    expect(front_door_ids).to include("PLVcmLmfz2uyA", "PLNtb969T2-l0")
    expect(archive_ids).to include("PLCun5kLIQkSQ", "PLgmTADxYKzzZItmN7yuhTCzzF3YC7kqGK")
    expect(private_ids).to include("PLYCKmHMYvC7s", "PLgmTADxYKzzbnQuvvA35qqPwRKbie-vF1")

    actions = report[:cleanup_plan].map { |a| a[:action] }
    expect(actions).to include("update_playlist_description", "reconcile_playlist_privacy", "reconcile_member_video_privacy")
    expect(report.dig(:summary, :estimated_cleanup_units)).to be >= 150
  end
end
