# frozen_string_literal: true

require "rails_helper"

RSpec.describe EvergreenCandidateScoringService do
  let(:target) do
    MediaTarget.create!(
      slug: "ramblin-amblin",
      series_name: "Ramblin' & Amblin'",
      playlist_id: "PL_ACTIVE",
      vault_playlist_id: "PL_VAULT",
      ephemerality_enabled: true
    )
  end

  let(:ref_target) do
    MediaTarget.create!(
      slug: "the-sound-above",
      series_name: "The Sound Above",
      playlist_id: "PL_TSA"
    )
  end

  def create_asset(slug_target:, video_id:, title:, views:, likes: 0, comments: 0, duration: 45, privacy: "private", raw_payload: {})
    asset = MediaAsset.create!(
      media_target: slug_target,
      filename: "#{video_id}.mov",
      file_path: "/tmp/#{video_id}.mov",
      title: title,
      video_id: video_id,
      status: :processed,
      privacy: privacy
    )
    YoutubeVideo.create!(
      video_id: video_id,
      media_asset: asset,
      title: title,
      view_count: views,
      like_count: likes,
      comment_count: comments,
      duration_seconds: duration,
      privacy_status: privacy,
      raw_payload: raw_payload
    )
    asset
  end

  describe ".evaluate!" do
    it "flags shorts with likes, positive comments, or cohort-relative view breakouts while excluding external references" do
      create_asset(slug_target: ref_target, video_id: "EXT_1", title: "External Viral Video", views: 500_000, likes: 12_000)
      low = create_asset(slug_target: target, video_id: "OWN_LOW", title: "Quiet Walk (Short)", views: 2)
      create_asset(slug_target: target, video_id: "OWN_LOW_2", title: "Morning Train (Short)", views: 3)
      liked = create_asset(slug_target: target, video_id: "OWN_LIKED", title: "Angine de Poitrine (Short)", views: 18, likes: 2)
      commented = create_asset(
        slug_target: target,
        video_id: "OWN_COMMENT",
        title: "Black powder rifle (Short)",
        views: 15,
        comments: 1,
        raw_payload: { "comment_triage" => { "comment_count" => 1, "positive_count" => 1 } }
      )
      breakout = create_asset(slug_target: target, video_id: "OWN_HUBBARD", title: "CTA L Train Passing Hubbard St (Short)", views: 326)

      result = described_class.evaluate!(apply: true)

      expect(result[:candidates_marked]).to eq(3)
      expect(low.reload.evergreen_candidate?).to be(false)
      expect(liked.reload.evergreen_candidate?).to be(true)
      expect(commented.reload.evergreen_candidate?).to be(true)
      expect(breakout.reload.evergreen_candidate?).to be(true)
      expect(breakout.media_asset_events.where(event_type: "evergreen_candidate_detected").count).to eq(1)
    end

    it "detects YouTube Studio public drift on locally private assets" do
      asset = create_asset(slug_target: target, video_id: "DRIFT_1", title: "Manual Public Short", views: 4, privacy: "private")
      YoutubeVideo.find_by!(video_id: "DRIFT_1").update!(privacy_status: "public")

      result = described_class.evaluate!(apply: true)

      expect(result[:studio_drift_detected]).to eq(1)
      expect(asset.reload.evergreen_candidate?).to be(true)
    end
  end

  describe ".classify_comments" do
    it "counts positive comments and ignores negative spam" do
      triage = described_class.classify_comments([
        { "author" => "fan1", "text" => "Love this clip, awesome angle!", "like_count" => 1 },
        { "author" => "troll", "text" => "spam clickbait garbage", "like_count" => 0 }
      ])

      expect(triage["positive_count"]).to eq(1)
      expect(triage["negative_count"]).to eq(1)
    end
  end

  describe "content and transcript depth scoring" do
    it "flags substantive long-form craft and architecture talks even with low initial views" do
      talk = create_asset(
        slug_target: target,
        video_id: "OWN_TALK",
        title: "Stoicism and Systems Architecture",
        views: 4,
        duration: 900
      )
      talk.update!(
        duration_seconds: 900.0,
        transcript_text: ("Software craftsmanship and systems architecture reflection. " * 90)
      )

      result = described_class.evaluate!(apply: true)
      entry = result[:top_candidates].find { |c| c[:asset_id] == talk.id }
      expect(entry).to be_present
      expect(entry[:reasons]).to include("substantive_long_form")
      expect(talk.reload.evergreen_candidate?).to be(true)
    end
  end
end
