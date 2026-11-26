# frozen_string_literal: true

require "rails_helper"

RSpec.describe YoutubeDatalakeSyncJob, type: :job do
  it "delegates to YoutubeDatalakeSyncService with default min_reserve" do
    expect(YoutubeDatalakeSyncService).to receive(:sync!).with(
      min_reserve: YoutubeDatalakeSyncService::DEFAULT_MIN_QUOTA_RESERVE
    ).and_return({
      status: "synced",
      playlists_synced: 9,
      videos_synced: 431,
      snapshots_recorded: 431,
      remaining_units: 9975
    })

    result = described_class.perform_now
    expect(result[:status]).to eq("synced")
    expect(result[:videos_synced]).to eq(431)
  end
end
