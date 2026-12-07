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

    it "selects candidates using inter-target round-robin rotation" do
      target_second = MediaTarget.create!(
        slug: "studio-workbench-test",
        series_name: "Studio Workbench Test",
        playlist_id: "PLTest456"
      )

      allow(YoutubeQuotaService).to receive(:in_cooldown?).and_return(false)
      allow(YoutubeQuotaService).to receive(:can_afford?).with(:publish, upload_required: true).and_return(true)

      # Target 1 has older video, Target 2 has newer video
      _target1_video = MediaAsset.create!(
        media_target: target,
        filename: "t1_video.mp4",
        status: :enriched,
        recorded_at: 5.days.ago
      )
      target2_video = MediaAsset.create!(
        media_target: target_second,
        filename: "t2_video.mp4",
        status: :enriched,
        recorded_at: 1.day.ago
      )

      # Simulate target 1 having just dispatched
      RoundRobinPublishSelectorService.record_last_dispatched_target_id!(target.id)

      # Next dispatch must rotate to target 2 despite target 1 having older video
      expect { described_class.new.perform }
        .to have_enqueued_job(PublishMediaAssetJob).with(target2_video.id)
      expect(RoundRobinPublishSelectorService.last_dispatched_target_id).to eq(target_second.id)
    end
  end

  describe "#publish_in_flight?" do
    it "ignores a failed execution when its asset is back in the enriched queue" do
      asset = MediaAsset.create!(media_target: target, filename: "retry-ready.mp4", status: :enriched)
      job = SolidQueue::Job.create!(
        queue_name: PipelineConfigService.publish_queue,
        class_name: "PublishMediaAssetJob",
        arguments: PublishMediaAssetJob.new(asset.id).serialize
      )
      SolidQueue::FailedExecution.create!(job: job, exception: StandardError.new("interrupted"))

      expect(described_class.new.send(:publish_in_flight?)).to be false
    end

    it "ignores unfinished duplicate jobs for an already processed asset" do
      asset = MediaAsset.create!(media_target: target, filename: "done.mp4", status: :processed, video_id: "yt_done")
      SolidQueue::Job.enqueue(PublishMediaAssetJob.new(asset.id))

      expect(described_class.new.send(:publish_in_flight?)).to be false
    end

    it "keeps queued work for an enriched asset inside the global WIP limit" do
      asset = MediaAsset.create!(media_target: target, filename: "ready.mp4", status: :enriched)
      SolidQueue::Job.enqueue(PublishMediaAssetJob.new(asset.id))

      expect(described_class.new.send(:publish_in_flight?)).to be true
    end
  end

  describe "orphaned publish lane recovery" do
    it "recovers an orphaned stale publishing asset without remote state back to enriched and dispatches" do
      allow(YoutubeQuotaService).to receive(:in_cooldown?).and_return(false)
      allow(YoutubeQuotaService).to receive(:can_afford?).with(:publish, upload_required: true).and_return(true)

      orphaned = MediaAsset.create!(
        media_target: target,
        filename: "orphaned-no-session.mp4",
        status: :publishing,
        updated_at: 15.minutes.ago
      )

      expect { described_class.new.perform }
        .to have_enqueued_job(PublishMediaAssetJob).with(orphaned.id)
      expect(orphaned.reload.status).to eq("enriched")
      expect(orphaned.media_asset_events.pluck(:event_type)).to include("publication_lane_recovered")
    end

    it "moves an orphaned stale publishing asset with an upload session to failed and unblocks other assets" do
      allow(YoutubeQuotaService).to receive(:in_cooldown?).and_return(false)
      allow(YoutubeQuotaService).to receive(:can_afford?).with(:publish, upload_required: true).and_return(true)

      orphaned = MediaAsset.create!(
        media_target: target,
        filename: "orphaned-with-session.mp4",
        status: :publishing,
        youtube_upload_session_url: "https://www.googleapis.com/upload/youtube/v3/videos?upload_id=stale",
        updated_at: 15.minutes.ago
      )
      next_ready = MediaAsset.create!(
        media_target: target,
        filename: "next-ready.mp4",
        status: :enriched
      )

      expect { described_class.new.perform }
        .to have_enqueued_job(PublishMediaAssetJob).with(next_ready.id)
      expect(orphaned.reload.status).to eq("failed")
      expect(orphaned.error_message).to include("reconcile before retrying")
      expect(orphaned.media_asset_events.pluck(:event_type)).to include("publication_lane_reconciliation_required")
    end
  end
end
