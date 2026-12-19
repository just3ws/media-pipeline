# frozen_string_literal: true

require "rails_helper"

RSpec.describe YoutubeMediaCorrectionService do
  let(:target) do
    MediaTarget.create!(slug: "correction-target", series_name: "Correction Target",
      playlist_id: "PLCorrection", editorial_review_required: false)
  end
  let(:asset) do
    MediaAsset.create!(media_target: target, filename: "correction.mp4", file_path: "/tmp/correction.mp4",
      status: :processed, video_id: "old_video_id", privacy: "public", youtube_playlist_id: target.playlist_id,
      title: "Corrected audio", editorial_review_required: false)
  end

  describe ".queue_republication!" do
    it "retains the old ID in evidence and queues an upload into the existing publication lane" do
      expect do
        described_class.queue_republication!(asset: asset, rationale: "Remove the continuous bleep tone")
      end.to have_enqueued_job(PublishDispatchJob)

      asset.reload
      expect(asset).to be_enriched
      expect(asset.video_id).to be_nil
      expect(asset.youtube_playlist_id).to be_nil
      event = asset.media_asset_events.find_by!(event_type: "youtube_media_correction_queued")
      expect(event.details).to include("previous_video_id" => "old_video_id", "source_preserved" => true)
      expect(described_class.pending?(asset)).to be(true)
    end

    it "requires a rationale and leaves the published asset untouched" do
      expect do
        described_class.queue_republication!(asset: asset, rationale: " ")
      end.to raise_error(ArgumentError, /rationale/)

      expect(asset.reload).to be_processed
      expect(asset.video_id).to eq("old_video_id")
      expect(asset.media_asset_events.where(event_type: "youtube_media_correction_queued")).to be_empty
    end
  end

  describe ".finalize_pending!" do
    it "redirects the old video only after the corrected ID exists" do
      described_class.queue_republication!(asset: asset, rationale: "Remove the continuous bleep tone")
      queued = asset.media_asset_events.find_by!(event_type: "youtube_media_correction_queued")
      asset.update!(status: :processed, video_id: "corrected_video_id")
      allow(CanonicalSupersedeService).to receive(:supersede_video!).and_return("old_video_id")

      expect(described_class.finalize_pending!(asset: asset)).to be(true)
      expect(CanonicalSupersedeService).to have_received(:supersede_video!).with(
        hash_including(legacy_video_id: "old_video_id", canonical_asset: asset, reason: "legacy")
      )
      completed = asset.media_asset_events.find_by!(event_type: "youtube_media_correction_completed")
      expect(completed.details).to include("correction_id" => queued.details["correction_id"],
        "previous_video_id" => "old_video_id", "corrected_video_id" => "corrected_video_id")
      expect(described_class.pending?(asset)).to be(false)
    end
  end
end
