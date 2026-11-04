# frozen_string_literal: true

require "rails_helper"

RSpec.describe PublishDispatchJob, type: :job do
  let(:target) do
    MediaTarget.create!(
      slug: "ramblin-amblin",
      series_name: "Ramblin' & Amblin'",
      playlist_id: "PLTest123"
    )
  end

  describe "#perform" do
    it "halts when quota cooldown is active" do
      allow(YoutubeQuotaService).to receive(:in_cooldown?).and_return(true)

      expect(PublishMediaAssetJob).not_to receive(:perform_later)
      result = described_class.new.perform
      expect(result).to eq(0)
    end

    it "halts when quota units budget cannot afford a publish" do
      allow(YoutubeQuotaService).to receive(:in_cooldown?).and_return(false)
      allow(YoutubeQuotaService).to receive(:can_afford?).with(:publish, upload_required: true).and_return(false)
      MediaAsset.create!(media_target: target, filename: "blocked.mp4", status: :enriched)

      expect(PublishMediaAssetJob).not_to receive(:perform_later)
      result = described_class.new.perform
      expect(result).to eq(0)
    end

    it "dispatches oldest enriched candidate to PublishMediaAssetJob" do
      allow(YoutubeQuotaService).to receive(:in_cooldown?).and_return(false)
      allow(YoutubeQuotaService).to receive(:can_afford?).with(:publish, upload_required: true).and_return(true)

      older_asset = MediaAsset.create!(
        media_target: target,
        filename: "VID_20261021_090000.mp4",
        status: :enriched,
        recorded_at: 2.days.ago,
        created_at: 2.days.ago
      )
      _newer_asset = MediaAsset.create!(
        media_target: target,
        filename: "VID_20261022_090000.mp4",
        status: :enriched,
        recorded_at: 1.day.ago,
        created_at: 1.day.ago
      )

      expect { described_class.new.perform }
        .to have_enqueued_job(PublishMediaAssetJob).with(older_asset.id)
    end
  end

  describe "#publish_in_flight?" do
    it "ignores unfinished duplicate jobs for an already processed asset" do
      asset = MediaAsset.create!(media_target: target, filename: "done.mp4", status: :processed, video_id: "yt_done")
      job = instance_double(SolidQueue::Job, arguments: { "arguments" => [asset.id] })
      allow(SolidQueue::ClaimedExecution).to receive_message_chain(:joins, :where, :exists?).and_return(false)
      allow(SolidQueue::Job).to receive(:where).and_return([job])

      expect(described_class.new.send(:publish_in_flight?)).to be false
    end

    it "keeps queued work for an enriched asset inside the global WIP limit" do
      asset = MediaAsset.create!(media_target: target, filename: "ready.mp4", status: :enriched)
      job = instance_double(SolidQueue::Job, arguments: { "arguments" => [asset.id] })
      allow(SolidQueue::ClaimedExecution).to receive_message_chain(:joins, :where, :exists?).and_return(false)
      allow(SolidQueue::Job).to receive(:where).and_return([job])

      expect(described_class.new.send(:publish_in_flight?)).to be true
    end
  end
end
