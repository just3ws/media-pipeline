# frozen_string_literal: true

require "rails_helper"

RSpec.describe VideoReconciliationService do
  it "fetches linked video metadata in batches and compares each local asset" do
    target = MediaTarget.create!(slug: "ramblin-amblin", series_name: "Ramblin' & Amblin'", playlist_id: "PLTest123")
    assets = %w[abcdefghijk lmnopqrstuv].map.with_index do |video_id, index|
      MediaAsset.create!(
        media_target: target,
        filename: "recording-#{index}.mp4",
        video_id: video_id,
        title: "Local title #{index}",
        description: "Description #{index}",
        privacy: "public",
        status: :processed
      )
    end
    client = instance_double(YoutubeClient, get_playlist_items: [])
    remote_videos = assets.map do |asset|
      {
        "id" => asset.video_id,
        "snippet" => { "title" => asset.title, "description" => asset.description, "publishedAt" => "2026-10-20T10:00:00Z" },
        "status" => { "privacyStatus" => asset.privacy },
        "contentDetails" => { "duration" => "PT1M" },
        "statistics" => { "viewCount" => "4" }
      }
    end
    expect(client).to receive(:get_videos).with(assets.map(&:video_id)).and_return(remote_videos)
    expect(client).not_to receive(:get_video)

    report = described_class.new.call(include_youtube: true, client: client).fetch(:youtube)

    expect(report[:checked]).to eq(2)
    expect(report[:found]).to eq(2)
    expect(report[:errors]).to be_empty
    expect(report[:metadata_drift]).to be_empty
  end
end
