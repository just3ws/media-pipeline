# frozen_string_literal: true

require "rails_helper"

RSpec.describe YoutubeTitleReconciliationService do
  let(:target) { MediaTarget.create!(slug: "errata", series_name: "Errata", channel_handle: "@whoistechcmty", playlist_id: "PL123") }
  let(:client) { instance_double(YoutubeClient) }

  it "reports title drift read-only and preserves review holds" do
    drifted = MediaAsset.create!(media_target: target, filename: "one.mp4", status: :processed,
      title: "Approved title", video_id: "video000001")
    held = MediaAsset.create!(media_target: target, filename: "two.mp4", status: :blocked,
      title: "Needs human review", video_id: "video000002",
      sidecar_data: { "title_review" => { "status" => "review_required" } })
    allow(client).to receive(:get_videos).with([drifted.video_id]).and_return([
      { "id" => drifted.video_id, "snippet" => { "title" => "Old title" } }
    ])
    allow(YoutubeQuotaService).to receive(:can_afford?).and_return(true)

    report = described_class.new.call(target: target, client: client)

    expect(report[:assets].map { |row| row[:status] }).to contain_exactly("title_drift", "skipped_review_required")
    expect(YoutubeQuotaService).not_to have_received(:can_afford?)
    expect(drifted.reload.title).to eq("Approved title")
    expect(held.reload.status).to eq("blocked")
  end

  it "preflights all title update quota before applying any repair" do
    assets = 2.times.map do |index|
      MediaAsset.create!(media_target: target, filename: "#{index}.mp4", status: :processed,
        title: "Approved #{index}", video_id: "video00000#{index}")
    end
    allow(client).to receive(:get_videos).and_return(assets.map { |asset| { "id" => asset.video_id, "snippet" => { "title" => "Old" } } })
    allow(YoutubeQuotaService).to receive(:can_afford?).with(100).and_return(false)
    expect(client).not_to receive(:update_video)

    expect { described_class.new.call(target: target, apply: true, client: client) }
      .to raise_error(/No titles were changed/)
    expect(assets.map { |asset| asset.reload.title }).to eq(["Approved 0", "Approved 1"])
  end

  it "repairs confirmed drift using only the remote title field" do
    asset = MediaAsset.create!(media_target: target, filename: "one.mp4", status: :processed,
      title: "Approved", video_id: "video000001")
    remote = { "id" => asset.video_id, "snippet" => { "title" => "Old", "description" => "Keep" } }
    allow(client).to receive(:get_videos).and_return([remote])
    allow(YoutubeQuotaService).to receive(:can_afford?).with(50).and_return(true)
    expect(client).to receive(:update_video) do |_video_id, payload|
      expect(payload).to eq("snippet" => { "title" => "Approved", "description" => "Keep" })
    end

    report = described_class.new.call(target: target, apply: true, client: client)

    expect(report[:assets].first[:status]).to eq("updated")
    expect(asset.reload.title).to eq("Approved")
  end
end
