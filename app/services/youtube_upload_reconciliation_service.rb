# frozen_string_literal: true

class YoutubeUploadReconciliationService
  YOUTUBE_VIDEO_ID_PATTERN = /\A[A-Za-z0-9_-]{11}\z/

  def attach_existing_video!(identifier, video_id:)
    unless video_id.to_s.match?(YOUTUBE_VIDEO_ID_PATTERN)
      raise ArgumentError, "Provide an 11-character YouTube video ID verified in YouTube Studio."
    end

    asset = find_asset!(identifier)
    cancel_requested = false
    asset.with_lock do
      ensure_ambiguous_upload!(asset)
      previous_status = asset.status
      cancel_requested = asset.cancel_requested_at.present?
      if MediaAsset.where(video_id: video_id).where.not(id: asset.id).exists?
        raise ArgumentError, "YouTube video ID #{video_id} is already assigned to another media asset."
      end
      asset.update!(
        video_id: video_id,
        youtube_upload_session_url: nil,
        status: cancel_requested ? :blocked : :uploaded,
        error_message: nil,
        error_context: nil
      )
      asset.record_event!("upload_outcome_reconciled", from_status: previous_status, to_status: cancel_requested ? "blocked" : "uploaded", details: {
        "resolution" => cancel_requested ? "operator_attached_video_for_cancellation" : "operator_attached_existing_video",
        "video_id" => video_id
      })
      unless cancel_requested
        raise "Could not enqueue publication completion for asset ##{asset.id}." unless PublishMediaAssetJob.perform_later(asset.id)
      end
    end
    asset.complete_cancel_after_remote_upload!(source: "upload_reconciliation") if cancel_requested
    asset
  end

  def confirm_no_video_and_retry!(identifier)
    asset = find_asset!(identifier)
    cancel_requested = false
    asset.with_lock do
      ensure_ambiguous_upload!(asset)
      previous_status = asset.status
      cancel_requested = asset.cancel_requested_at.present?
      asset.update!(
        youtube_upload_session_url: nil,
        status: cancel_requested ? :blocked : :enriched,
        error_message: nil,
        error_context: nil
      )
      asset.record_event!("upload_outcome_reconciled", from_status: previous_status, to_status: cancel_requested ? "blocked" : "enriched", details: {
        "resolution" => "operator_confirmed_no_remote_video",
        "cancellation_requested" => cancel_requested
      })
      unless cancel_requested
        raise "Could not enqueue publish dispatch for asset ##{asset.id}." unless PublishDispatchJob.perform_later
      end
    end
    asset.cancel_by_operator!(source: "upload_reconciliation", reason: asset.cancel_reason.presence || "operator_canceled", checkpoint: true) if cancel_requested
    asset
  end

  private

  def find_asset!(identifier)
    asset = if identifier.to_s.match?(/\A\d+\z/)
              MediaAsset.find_by(id: identifier.to_i)
    else
              MediaAsset.find_by(filename: identifier)
    end
    raise ArgumentError, "No media asset matches #{identifier.inspect}." unless asset

    asset
  end

  def ensure_ambiguous_upload!(asset)
    asset.reload
    ambiguous_event = asset.media_asset_events.exists?(event_type: "upload_outcome_ambiguous")
    interrupted = asset.blocked? && asset.media_asset_events.exists?(event_type: "interrupted_upload_requires_reconciliation")
    cancellation = asset.blocked? && asset.cancel_requested_at.present?
    unless asset.video_id.blank? && (cancellation || interrupted || (asset.failed? && asset.youtube_upload_session_url.present? && ambiguous_event))
      raise ArgumentError, "Asset ##{asset.id} is not a failed upload with a saved ambiguous session."
    end
  end
end
