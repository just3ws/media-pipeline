# frozen_string_literal: true

require "rails_helper"

RSpec.describe RetroactiveEnrichmentService do
  let(:target) do
    MediaTarget.create!(
      slug: "ramblin-amblin",
      series_name: "Ramblin' & Amblin'",
      playlist_id: "PLseries",
      description_template: "A walk and talk series."
    )
  end

  let(:asset) do
    MediaAsset.create!(
      media_target: target,
      filename: "VID_20261022_105246955.mp4",
      title: "VID_20261022_105246955",
      video_id: "yt_vid_456",
      status: "uploaded",
      recorded_at: Time.parse("2026-10-22 10:52:46 UTC"),
      transcript_text: "So the key takeaway here is you should automate your tests.",
      transcript_vtt: "WEBVTT\n\n00:00:00.000 --> 00:00:05.000\nSo the key takeaway here is you should automate your tests.\n"
    )
  end

  let(:client) { instance_double(YoutubeClient) }

  before do
    allow(client).to receive(:update_video)
    allow(client).to receive(:upload_caption)
    allow(SiteSyncService).to receive(:sync_asset!)
  end

  it "enriches existing uploaded asset with canonical title, description, and captions" do
    expect(client).to receive(:update_video).with(
      "yt_vid_456",
      hash_including("snippet" => hash_including("title" => "Ramblin' & Amblin' (2026-10-22): The key takeaway here is you should automate"))
    )
    expect(client).to receive(:upload_caption).with("yt_vid_456", asset.transcript_vtt)
    expect(SiteSyncService).to receive(:sync_asset!).with(asset)

    described_class.enrich_asset!(asset, client: client)

    asset.reload
    expect(asset.title).to eq("Ramblin' & Amblin' (2026-10-22): The key takeaway here is you should automate")
  end
end
