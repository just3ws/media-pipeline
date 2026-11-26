# frozen_string_literal: true

require "rails_helper"

RSpec.describe SyncValidatorService do
  let(:target) { MediaTarget.create!(slug: "test-series", series_name: "Test Series", playlist_id: "PLTest123") }
  let(:asset) do
    MediaAsset.create!(
      media_target: target,
      filename: "test.mp4",
      video_id: "abc123xyz89",
      title: "Local Title",
      description: "Local Description",
      privacy: "public",
      status: :processed
    )
  end

  describe ".validate_asset" do
    it "marks asset as in_sync when local and remote match" do
      fake_client = instance_double(YoutubeClient, authenticated?: true)
      allow(YoutubeClient).to receive(:new).and_return(fake_client)
      allow(fake_client).to receive(:get_video).with("abc123xyz89").and_return({
        "snippet" => {
          "title" => "Local Title",
          "description" => "Local Description"
        },
        "status" => { "privacyStatus" => "public" }
      })

      result = described_class.validate_asset(asset, client: fake_client)
      expect(result[:status]).to eq("in_sync")
      expect(asset.reload.sync_state).to eq("in_sync")
    end

    it "detects title drift when local title differs from YouTube" do
      fake_client = instance_double(YoutubeClient, authenticated?: true)
      allow(YoutubeClient).to receive(:new).and_return(fake_client)
      allow(fake_client).to receive(:get_video).with("abc123xyz89").and_return({
        "snippet" => {
          "title" => "Different Remote Title",
          "description" => "Local Description"
        },
        "status" => { "privacyStatus" => "public" }
      })

      result = described_class.validate_asset(asset, client: fake_client)
      expect(result[:status]).to eq("drift_detected")
      expect(result[:diffs]).to include("title_drift")
      expect(asset.reload.sync_state).to eq("drift_detected")
    end
  end

  describe ".validate_all" do
    it "batches remote lookups with get_videos instead of calling get_video per asset" do
      asset # ensure created
      fake_client = instance_double(YoutubeClient)
      expect(fake_client).to receive(:get_videos).with(["abc123xyz89"]).and_return([
        {
          "id" => "abc123xyz89",
          "snippet" => { "title" => "Local Title", "description" => "Local Description" },
          "status" => { "privacyStatus" => "public" }
        }
      ])
      expect(fake_client).not_to receive(:get_video)

      results = described_class.validate_all(client: fake_client)
      expect(results[:in_sync]).to eq(1)
    end
  end
end
