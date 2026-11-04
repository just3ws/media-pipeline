# frozen_string_literal: true

require "rails_helper"

RSpec.describe MediaRecoveryService do
  describe "#queue_hydration!" do
    let(:target) do
      MediaTarget.create!(slug: "ramblin-amblin", series_name: "Ramblin' & Amblin'", playlist_id: "PLTest123")
    end
    let(:file) do
      Tempfile.new(["online-only", ".mp4"]).tap do |source|
        source.write("source bytes")
        source.flush
      end
    end
    let(:asset) do
      MediaAsset.create!(
        media_target: target,
        filename: File.basename(file.path),
        file_path: file.path,
        file_size_bytes: File.size(file.path),
        status: :failed,
        youtube_upload_session_url: "preserve-this-session"
      )
    end

    after { file.close! }

    it "queues online-only sources for on-demand hydration and preserves upload resume state" do
      expect { described_class.new.queue_hydration!(asset.id) }
        .to have_enqueued_job(HydrateMediaAssetJob).with(asset.id)

      expect(asset.reload).to be_hydrating
      expect(asset.youtube_upload_session_url).to eq("preserve-this-session")
      expect(asset.media_asset_events.where(event_type: "recovery_hydration_queued")).to exist
    end

    it "does not enqueue a second hydration for an asset already in flight" do
      asset.begin_hydration!

      expect do
        described_class.new.queue_hydration!(asset.id)
      end.to raise_error(ArgumentError, /already hydrating/)
      expect(HydrateMediaAssetJob).not_to have_been_enqueued.with(asset.id)
    end

    it "does not let generic recovery retry a requested cancellation" do
      asset.update!(status: :blocked, cancel_requested_at: Time.current, cancel_requested_by: "dashboard")

      expect { described_class.new.queue_hydration!(asset.id) }
        .to raise_error(ArgumentError, /Resolve the requested cancellation/)
      expect(HydrateMediaAssetJob).not_to have_been_enqueued.with(asset.id)
    end
  end
end
