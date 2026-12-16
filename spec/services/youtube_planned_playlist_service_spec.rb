# frozen_string_literal: true

require "rails_helper"

RSpec.describe YoutubePlannedPlaylistService do
  describe ".call" do
    it "reports planned playlists in dry-run mode at 0 API units" do
      result = described_class.call(apply: false)

      expect(result[:apply]).to be false
      expect(result[:planned].size).to eq(5)
      expect(result[:estimated_total_units]).to eq(250)
      expect(result[:created]).to be_empty
    end

    it "creates missing playlists idempotently and writes through to YoutubePlaylist when apply is true" do
      allow(YoutubeQuotaService).to receive(:in_cooldown?).and_return(false)
      allow(YoutubeQuotaService).to receive(:remaining_units).and_return(500)

      YoutubePlaylist.create!(
        playlist_id: "PL_EXISTING_1",
        title: "Mike Hall: Talks, Keynotes & Guest Appearances",
        privacy_status: "public",
        synced_at: Time.current
      )

      client = instance_double(YoutubeClient)
      allow(client).to receive(:get_playlists).and_return([])
      expect(client).to receive(:create_public_playlist).exactly(4).times.and_return(
        { "id" => "PL_CREATED_1" },
        { "id" => "PL_CREATED_2" },
        { "id" => "PL_CREATED_3" },
        { "id" => "PL_CREATED_4" }
      )

      result = described_class.call(apply: true, client: client)
      expect(result[:existing].size).to eq(1)
      expect(result[:created].size).to eq(4)
      expect(YoutubePlaylist.find_by(playlist_id: "PL_CREATED_1")).to be_present
      expect(YoutubePlaylist.find_by(playlist_id: "PL_CREATED_2")).to be_present
      expect(YoutubePlaylist.find_by(playlist_id: "PL_CREATED_3")).to be_present
      expect(YoutubePlaylist.find_by(playlist_id: "PL_CREATED_4")).to be_present
    end

    it "skips creation cleanly when quota is exhausted" do
      allow(YoutubeQuotaService).to receive(:in_cooldown?).and_return(false)
      allow(YoutubeQuotaService).to receive(:remaining_units).and_return(0)

      result = described_class.call(apply: true)
      expect(result[:created]).to be_empty
      expect(result[:skipped_quota].size).to eq(5)
    end
  end
end
