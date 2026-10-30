# frozen_string_literal: true

require "rails_helper"
require "tempfile"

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
      transcript_text: "The key takeaway is to automate your tests. Teams benefit from repeatable validation, clear feedback, stable environments, and small changes that reveal failures early. Automation creates confidence, improves collaboration, and gives engineers more time to reason about design instead of repeating manual checks.",
      transcript_vtt: "WEBVTT\n\n00:00:00.000 --> 00:00:05.000\nSo the key takeaway here is you should automate your tests.\n"
    )
  end

  let(:client) { instance_double(YoutubeClient) }

  before do
    allow(client).to receive(:update_video)
    allow(client).to receive(:upload_caption)
    allow(SiteSyncService).to receive(:sync_asset!)
    allow(VideoTitleCurationService).to receive(:curate).and_return(
      VideoTitleCurationService::Result.new(
        title: "Automating Tests for Reliable Software | Ramblin' & Amblin' | Oct 22, 2026",
        topic: "Automating Tests for Reliable Software",
        status: "generated",
        reason: nil
      )
    )
  end

  it "enriches existing uploaded asset with canonical title, description, and captions" do
    expect(client).to receive(:update_video).with(
      "yt_vid_456",
      hash_including("snippet" => hash_including("title" => "Automating Tests for Reliable Software | Ramblin' & Amblin' | Oct 22, 2026"))
    )
    expect(client).to receive(:upload_caption).with("yt_vid_456", asset.transcript_vtt)
    expect(SiteSyncService).to receive(:sync_asset!).with(asset)

    described_class.enrich_asset!(asset, client: client)

    asset.reload
    expect(asset.title).to eq("Automating Tests for Reliable Software | Ramblin' & Amblin' | Oct 22, 2026")
  end

  it "preserves an existing title when transcript evidence is too sparse" do
    asset.update!(title: "Existing Human Title", transcript_text: "A few unclear words here.", transcript_vtt: "WEBVTT\n")
    allow(VideoTitleCurationService).to receive(:curate).and_return(
      VideoTitleCurationService::Result.new(
        title: nil, topic: nil, status: "review_required", reason: "Transcript is too sparse"
      )
    )
    expect(client).to receive(:update_video).with(
      "yt_vid_456",
      hash_including("snippet" => hash_including("title" => "Existing Human Title"))
    )

    described_class.enrich_asset!(asset, client: client)

    expect(asset.reload.title).to eq("Existing Human Title")
    expect(asset.sidecar_data.dig("title_review", "status")).to eq("approved")
  end

  it "re-transcribes an existing short transcript before title curation" do
    Tempfile.create(["retroactive", ".mp4"]) do |media|
      asset.update!(
        file_path: media.path,
        title: "Ramblin' & Amblin' (2026-10-22): Looking at something",
        transcript_text: "A few unclear words here.",
        transcript_vtt: "WEBVTT\n"
      )
      transcript = Array.new(50, "evidence").join(" ")
      job = instance_double(ProcessMediaAssetJob)
      allow(ProcessMediaAssetJob).to receive(:new).and_return(job)
      allow(job).to receive(:send).with(:extract_audio, media.path).and_return("/tmp/audio.wav")
      allow(job).to receive(:send).with(:transcribe_audio, "/tmp/audio.wav", target).and_return(
        text: transcript, vtt: "WEBVTT\n\n00:00:00.000 --> 00:00:05.000\nEvidence\n"
      )
      expect(VideoTitleCurationService).to receive(:curate).with(
        hash_including(transcript: transcript)
      ).and_return(VideoTitleCurationService::Result.new(
        title: "Reliable Testing Practices | Ramblin' & Amblin' | Oct 22, 2026",
        topic: "Reliable Testing Practices",
        status: "generated"
      ))

      described_class.enrich_asset!(asset, client: client)

      expect(asset.reload.transcript_text).to eq(transcript)
    end
  end
end
