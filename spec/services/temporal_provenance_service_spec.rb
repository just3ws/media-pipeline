# frozen_string_literal: true

require "rails_helper"

RSpec.describe TemporalProvenanceService do
  let(:target) do
    MediaTarget.create!(
      slug: "the-sound-above",
      series_name: "The Sound Above",
      playlist_id: "PLProvenanceTest"
    )
  end

  it "supersedes reupload EXIF with conference origin and compounds confidence on corroboration" do
    asset = MediaAsset.create!(
      media_target: target,
      filename: "railsconf_2014_reupload.mp4",
      status: "processed",
      title: "RailsConf 2014 Re-upload",
      video_id: "yt_rc14",
      recorded_at: Time.utc(2022, 5, 14, 12, 0, 0),
      duration_seconds: 2400.0
    )
    asset.chunks.create!(
      chunk_index: 0,
      start_seconds: 60.0,
      end_seconds: 95.0,
      content: "Speaking at RailsConf 2014 about software architecture."
    )

    described_class.record_claim!(
      asset,
      kind: "reupload_exif",
      start_at: "2022-05-14T12:00:00Z",
      source: "youtube_upload_exif",
      milestone: { kind: "youtube_reupload", at: "2022-05-14T12:00:00Z", label: "Re-uploaded to YouTube" }
    )
    expect(asset.reload.origin_confidence).to eq(20)

    described_class.record_claim!(
      asset,
      kind: "transcript_context",
      start_at: "2014-04-22T00:00:00Z",
      end_at: "2014-04-25T23:59:59Z",
      source: "transcript_conference_cue",
      note: "Speaker references RailsConf 2014"
    )
    expect(asset.reload.origin_confidence).to eq(75)
    expect(asset.temporal_provenance.dig("resolved", "superseded_exif")).to be(true)

    described_class.record_claim!(
      asset,
      kind: "schedule_match",
      start_at: "2014-04-23T14:00:00Z",
      end_at: "2014-04-23T14:40:00Z",
      source: "railsconf_2014_schedule"
    )
    expect(asset.reload.origin_confidence).to be > 88

    allow(EmbeddingService).to receive(:embed).and_return(nil)
    timeline = TranscriptTimelineService.query(topics: "RailsConf 2014")
    ev = timeline[:events].first
    expect(ev[:recorded_date]).to eq("2014-04-23")
    expect(ev[:superseded_exif]).to be(true)
    expect(ev[:confidence_score]).to be > 88
    expect(ev[:lineage_milestones].first["label"]).to eq("Re-uploaded to YouTube")
  end
end
