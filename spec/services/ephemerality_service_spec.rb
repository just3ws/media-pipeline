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
        "contentDetails" => { "videoId" => "yt_3", "videoPublishedAt" => (now - 5.days).iso8601 }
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

  it "skips reconciliation if target has ephemerality disabled" do
    target.update!(ephemerality_enabled: false)
    expect(client).not_to receive(:get_playlist_items)
    described_class.reconcile!(target, client: client)
  end
end
