# frozen_string_literal: true

require "rails_helper"

RSpec.describe YoutubeUploadReconciliationService do
  let(:target) do
    MediaTarget.create!(slug: "ramblin-amblin", series_name: "Ramblin' & Amblin'", playlist_id: "PLTest123")
  end
  let(:asset) do
    record = MediaAsset.create!(
      media_target: target,
      filename: "ambiguous-upload.mp4",
      file_path: "/tmp/ambiguous-upload.mp4",
      status: :failed,
      title: "Ambiguous Upload",
      error_message: "YouTube upload outcome is ambiguous",
      youtube_upload_session_url: "https://www.googleapis.com/upload/youtube/v3/videos?upload_id=expired"
    )
    record.record_event!("upload_outcome_ambiguous", from_status: "publishing", to_status: "failed")
    record
  end

  it "attaches an operator-verified existing video and queues only publication completion" do
    expect { described_class.new.attach_existing_video!(asset.id, video_id: "AbCdEfGhI12") }
      .to have_enqueued_job(PublishMediaAssetJob).with(asset.id)

    expect(asset.reload).to have_attributes(
      status: "uploaded",
      video_id: "AbCdEfGhI12",
      youtube_upload_session_url: nil,
      error_message: nil
    )
    expect(asset.media_asset_events.where(event_type: "upload_outcome_reconciled", to_status: "uploaded")).to exist
  end

  it "clears the session and dispatches a new upload only after explicit no-video confirmation" do
    expect { described_class.new.confirm_no_video_and_retry!(asset.id) }
      .to have_enqueued_job(PublishDispatchJob)

    expect(asset.reload).to have_attributes(
      status: "enriched",
      video_id: nil,
      youtube_upload_session_url: nil,
      error_message: nil
    )
    expect(asset.media_asset_events.where(event_type: "upload_outcome_reconciled", to_status: "enriched")).to exist
  end

  it "rejects invalid IDs and assets without a failed ambiguous session" do
    expect { described_class.new.attach_existing_video!(asset.id, video_id: "short") }
      .to raise_error(ArgumentError, /11-character YouTube video ID/)

    asset.update!(youtube_upload_session_url: nil)
    expect { described_class.new.confirm_no_video_and_retry!(asset.id) }
      .to raise_error(ArgumentError, /ambiguous session/)
  end

  it "rejects a video ID already linked to a different asset" do
    MediaAsset.create!(media_target: target, filename: "other.mp4", status: :processed, video_id: "AbCdEfGhI12")

    expect { described_class.new.attach_existing_video!(asset.id, video_id: "AbCdEfGhI12") }
      .to raise_error(ArgumentError, /already assigned/)
  end

  it "completes a requested cancellation after attaching the verified remote video" do
    asset.update!(status: :blocked, cancel_requested_at: Time.current, cancel_requested_by: "dashboard", cancel_reason: "operator_invalid_recording")

    expect { described_class.new.attach_existing_video!(asset.id, video_id: "AbCdEfGhI12") }
      .not_to have_enqueued_job(PublishMediaAssetJob)

    expect(asset.reload).to be_canceled
    expect(asset.video_id).to eq("AbCdEfGhI12")
    expect(asset.media_asset_events.where(event_type: "asset_canceled_after_upload")).to exist
  end

  it "completes a requested cancellation after explicit no-video confirmation" do
    asset.update!(status: :blocked, cancel_requested_at: Time.current, cancel_requested_by: "dashboard", cancel_reason: "operator_invalid_recording")

    expect { described_class.new.confirm_no_video_and_retry!(asset.id) }
      .not_to have_enqueued_job(PublishDispatchJob)

    expect(asset.reload).to be_canceled
    expect(asset.youtube_upload_session_url).to be_nil
    expect(asset.media_asset_events.where(event_type: "asset_canceled")).to exist
  end
end
