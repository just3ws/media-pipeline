# frozen_string_literal: true

require "rails_helper"

RSpec.describe PostPublishDispatcher do
  let(:target) do
    MediaTarget.create!(
      slug: "studio-workbench",
      series_name: "Studio Workbench",
      playlist_id: "PLWorkbench123"
    )
  end

  let(:asset) do
    MediaAsset.create!(
      media_target: target,
      title: "The Ship of Theseus",
      filename: "workbench-ship-of-theseus.mp4",
      video_id: "test_vid_123",
      status: :processed
    )
  end

  describe ".dispatch!" do
    it "skips dispatch if video_id is blank" do
      asset.update!(video_id: nil)
      result = described_class.dispatch!(asset)
      expect(result.status).to eq(:skipped)
    end

    it "executes registered post-publish hooks and records completion event" do
      staged = PostPublishResult::Staged.new(path: "/tmp/post.md", post: PatreonCompanionPostService.generate_post(asset))
      allow(PatreonCompanionPostService).to receive(:stage_post!).and_return(staged)

      results = described_class.dispatch!(asset)

      expect(results[:patreon].status).to eq(:staged)
      expect(asset.media_asset_events.where(event_type: "post_publish_hook_completed")).to exist
    end

    it "handles hook errors gracefully without re-raising" do
      allow(PatreonCompanionPostService).to receive(:stage_post!).and_raise("Disk full error")

      results = described_class.dispatch!(asset)

      expect(results[:patreon].status).to eq(:failed)
      expect(results[:patreon].error).to eq("Disk full error")
      expect(asset.media_asset_events.where(event_type: "post_publish_hook_failed")).to exist
    end

    it "records a policy skip without reporting a hook failure" do
      allow(PatreonCompanionPostService).to receive(:stage_post!).and_return(
        PostPublishResult::Skipped.new(reason: "Series is digest-only")
      )

      results = described_class.dispatch!(asset)

      expect(results[:patreon].status).to eq(:skipped)
      expect(asset.media_asset_events.where(event_type: "post_publish_hook_skipped")).to exist
      expect(asset.media_asset_events.where(event_type: "post_publish_hook_failed")).not_to exist
    end

    it "rejects a hook's unsupported published result without claiming completion" do
      allow(PatreonCompanionPostService).to receive(:stage_post!).and_return({ status: :published })

      results = described_class.dispatch!(asset)

      expect(results[:patreon]).to be_a(PostPublishResult::Failed)
      expect(asset.media_asset_events.where(event_type: "post_publish_hook_completed")).not_to exist
    end
  end
end
