# frozen_string_literal: true

require "rails_helper"

RSpec.describe YoutubeDatalakeSyncJob, type: :job do
  it "delegates to YoutubeDatalakeSyncService and creates missing planned playlists when above reserve" do
    allow(YoutubeQuotaService).to receive(:remaining_units).and_return(9_975)
    expect(YoutubeDatalakeSyncService).to receive(:sync!).with(
      min_reserve: YoutubeDatalakeSyncService::DEFAULT_MIN_QUOTA_RESERVE
    ).and_return({
      status: "synced",
      playlists_synced: 9,
      videos_synced: 431,
      snapshots_recorded: 431,
      remaining_units: 9975
    })
    expect(YoutubePlannedPlaylistService).to receive(:call).with(apply: true).and_return({
      created: [{ "playlist_id" => "PL_COMPANION" }],
      existing: [],
      planned: [],
      skipped_quota: []
    })

    result = described_class.perform_now
    expect(result[:status]).to eq("synced")
    expect(result[:videos_synced]).to eq(431)
    expect(result.dig(:planned_playlists, :created).size).to eq(1)
  end
end
