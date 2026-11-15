# frozen_string_literal: true

require "rails_helper"

RSpec.describe PatreonActivityDigestService do
  let(:target) do
    MediaTarget.create!(slug: "ramblin-amblin", series_name: "Ramblin' & Amblin'", playlist_id: "PLRamblin123")
  end
  let(:tmp_dir) { Dir.mktmpdir("patreon_activity_digest") }
  let(:as_of) { Time.use_zone("America/Chicago") { Time.zone.parse("2026-11-01 08:00:00") } }

  before do
    stub_const("PatreonActivityDigestService::LOCAL_POSTS_DIR", tmp_dir)
  end

  after do
    FileUtils.rm_rf(tmp_dir)
  end

  it "stages one manual public-feed digest for the prior calendar month" do
    MediaAsset.create!(
      media_target: target,
      title: "A public recording",
      filename: "public-recording.mp4",
      video_id: "public123",
      status: :processed,
      privacy: "public",
      published_at: Time.use_zone("America/Chicago") { Time.zone.parse("2026-10-31 10:00:00") }
    )
    MediaAsset.create!(
      media_target: target,
      title: "A private recording",
      filename: "private-recording.mp4",
      video_id: "private123",
      status: :processed,
      privacy: "private",
      published_at: Time.use_zone("America/Chicago") { Time.zone.parse("2026-10-31 11:00:00") }
    )
    event_only_asset = MediaAsset.create!(
      media_target: target,
      title: "A recording with a completion event",
      filename: "event-only-recording.mp4",
      video_id: "eventonly123",
      status: :processed,
      privacy: "public",
      published_at: nil
    )
    MediaAssetEvent.create!(
      media_asset: event_only_asset,
      event_type: "completed",
      from_status: "publishing",
      to_status: "processed",
      created_at: Time.use_zone("America/Chicago") { Time.zone.parse("2026-10-31 12:00:00") }
    )

    result = described_class.stage_monthly!(as_of: as_of)

    expect(result["video_count"]).to eq(2)
    expect(result["videos"].map { |video| video["video_id"] }).to eq(%w[public123 eventonly123])
    expect(result["publication_status"]).to eq("awaiting_manual_publish")
    expect(result["audience_recommendation"]).to eq("public_or_free")
    expect(File).to exist(File.join(tmp_dir, "ramblin-amblin-activity-2026-10.md"))
    expect(File).not_to exist(File.join(tmp_dir, "ramblin-amblin-activity-2026-11.md"))
  end

  it "skips quiet months without staging an empty Patreon draft" do
    result = described_class.stage_monthly!(as_of: as_of)

    expect(result).to be_a(PostPublishResult::Skipped)
    expect(Dir.children(tmp_dir)).to be_empty
  end
end
