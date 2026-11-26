# frozen_string_literal: true

require "rails_helper"

RSpec.describe YoutubePublishPlannerService do
  let!(:target_a) do
    MediaTarget.create!(
      slug: "phalanx-duel",
      series_name: "Phalanx Duel",
      playlist_id: "PL_PD",
      default_privacy: "public",
      editorial_review_required: false
    )
  end

  let!(:target_b) do
    MediaTarget.create!(
      slug: "ramblin-amblin",
      series_name: "Ramblin' & Amblin'",
      playlist_id: "PL_RA",
      default_privacy: "public",
      editorial_review_required: false
    )
  end

  let!(:older_ep1) do
    MediaAsset.create!(
      media_target: target_a,
      filename: "ep-01-intro.mp4",
      title: "Old Intro",
      status: "processed",
      video_id: "oldEp01Vid1",
      transcript_text: "old transcript",
      transcript_vtt: "WEBVTT\n\n00:00:00.000 --> 00:00:02.000\nold"
    )
  end

  let!(:new_ep1) do
    MediaAsset.create!(
      media_target: target_a,
      filename: "ep-01-intro-guide-20261126.mp4",
      title: "New Intro",
      status: "enriched",
      editorial_review_required: false,
      transcript_text: "new transcript",
      transcript_vtt: "WEBVTT\n\n00:00:00.000 --> 00:00:02.000\nnew"
    )
  end

  let!(:ra_video) do
    MediaAsset.create!(
      media_target: target_b,
      filename: "walk-20261126.mp4",
      title: "Morning Walk",
      status: "enriched",
      editorial_review_required: false,
      transcript_text: "walk transcript",
      transcript_vtt: "WEBVTT\n\n00:00:00.000 --> 00:00:02.000\nwalk"
    )
  end

  before do
    allow(YoutubeQuotaService).to receive(:in_cooldown?).and_return(false)
    allow(YoutubeQuotaService).to receive(:remaining_units).and_return(0)
    allow(YoutubeQuotaService).to receive(:remaining_video_upload_calls).and_return(90)
    allow(YoutubeQuotaService).to receive(:daily_budget).and_return(10_000)
    allow(YoutubeQuotaService).to receive(:daily_video_upload_limit).and_return(100)
  end

  it "plans enriched videos across quota windows and flags superseded episodes" do
    plan = described_class.call(include_captions: true)

    expect(plan[:summary][:ready_to_publish]).to eq(2)
    expect(plan[:summary][:superseded_episodes]).to eq(1)
    expect(plan[:summary][:days_to_drain]).to eq(1)
    expect(plan[:assumptions][:unit_cost_per_publish]).to eq(501)

    day1 = plan[:schedule].first
    expect(day1[:day_offset]).to eq(1)
    expect(day1[:planned_count]).to eq(2)

    pd_item = day1[:items].find { |i| i[:asset_id] == new_ep1.id }
    expect(pd_item[:supersedes_video_id]).to eq("oldEp01Vid1")
    expect(pd_item[:episode_key]).to eq("ep-01-intro")
  end

  it "models higher daily capacity when include_captions is false" do
    plan = described_class.call(include_captions: false)
    expect(plan[:assumptions][:unit_cost_per_publish]).to eq(101)
    expect(plan[:assumptions][:daily_publish_capacity]).to eq(99)
  end
end
