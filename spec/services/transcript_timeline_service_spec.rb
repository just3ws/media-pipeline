# frozen_string_literal: true

require "rails_helper"

RSpec.describe TranscriptTimelineService do
  let(:target) do
    MediaTarget.create!(
      slug: "ramblin-amblin",
      series_name: "Ramblin' & Amblin'",
      playlist_id: "PLTimelineTest"
    )
  end

  before do
    allow(EmbeddingService).to receive(:embed).and_return(nil)
  end

  it "orders multi-topic matches chronologically and computes year buckets" do
    older = MediaAsset.create!(
      media_target: target,
      filename: "scna_2015.mp4",
      status: "processed",
      title: "Craftsmanship in 2015",
      video_id: "yt_2015",
      recorded_at: Time.utc(2015, 11, 14, 0, 0, 0),
      duration_seconds: 600.0
    )
    older.chunks.create!(
      chunk_index: 0,
      start_seconds: 90.0,
      end_seconds: 120.0,
      content: "Software craftsmanship and deliberate practice in 2015."
    )

    newer = MediaAsset.create!(
      media_target: target,
      filename: "VID_20261107_100000.mp4",
      status: "processed",
      title: "Strangler Fig Walk",
      video_id: "yt_2026",
      recorded_at: Time.utc(2026, 11, 7, 16, 20, 0),
      duration_seconds: 1200.0
    )
    newer.chunks.create!(
      chunk_index: 0,
      start_seconds: 900.0,
      end_seconds: 940.0,
      content: "Applying the strangler fig pattern to legacy systems."
    )

    result = described_class.query(topics: "craftsmanship, strangler fig", include_overlaps: true)

    expect(result[:topics]).to eq(["craftsmanship", "strangler fig"])
    expect(result[:total_events]).to eq(2)
    expect(result[:years]).to eq(%w[2015 2026])
    expect(result[:events].map { |e| e[:asset_id] }).to eq([older.id, newer.id])
    expect(result[:events].first[:temporal_confidence]).to eq("date_only")
    expect(result[:events].last[:temporal_confidence]).to eq("high")
    expect(result[:events].last[:timestamp_label]).to eq("15:00")
    expect(result[:events].last[:youtube_url]).to eq("https://youtu.be/yt_2026?t=900")
    expect(result[:buckets].size).to eq(2)
    expect(result[:overlaps][:overlap_count]).to eq(0)
  end

  it "anchors VID_ filenames to start time so back-to-back clips do not falsely overlap" do
    first = MediaAsset.create!(
      media_target: target,
      filename: "VID_20261021_093114693.mp4",
      status: "processed",
      recorded_at: Time.utc(2026, 10, 21, 14, 33, 45),
      duration_seconds: 149.0
    )
    second = MediaAsset.create!(
      media_target: target,
      filename: "VID_20261021_093456555.mp4",
      status: "processed",
      recorded_at: Time.utc(2026, 10, 21, 14, 35, 52),
      duration_seconds: 60.0
    )

    expect(described_class.effective_interval(first)[:source]).to eq("filename_start")
    expect(described_class.effective_interval(second)[:source]).to eq("filename_start")

    audit = described_class.audit_overlaps(target_id: target.id)
    expect(audit[:checked_assets]).to eq(2)
    expect(audit[:overlap_count]).to eq(0)
  end
end
