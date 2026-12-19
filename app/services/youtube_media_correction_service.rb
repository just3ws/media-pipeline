# frozen_string_literal: true

class YoutubeMediaCorrectionService
  def self.queue_republication!(asset:, rationale:)
    new.queue_republication!(asset: asset, rationale: rationale)
  end

  def self.pending?(asset)
    event = asset.media_asset_events.where(event_type: "youtube_media_correction_queued")
      .order(:created_at, :id).last
    return false unless event

    correction_id = event.details.to_h["correction_id"].to_s
    return false if correction_id.blank?

    !asset.media_asset_events.where(event_type: "youtube_media_correction_completed")
      .where("details ->> 'correction_id' = ?", correction_id).exists?
  end

  def self.finalize_pending!(asset:, client: YoutubeClient.new)
    return false unless pending?(asset)

    event = asset.media_asset_events.where(event_type: "youtube_media_correction_queued")
      .order(:created_at, :id).last
    return false unless event && asset.video_id.present?

    details = event.details.to_h
    correction_id = details["correction_id"].to_s
    previous_video_id = details["previous_video_id"].to_s
    return false if correction_id.blank? || previous_video_id.blank? || previous_video_id == asset.video_id

    already_finalized = asset.media_asset_events.where(event_type: "youtube_media_correction_completed")
      .where("details ->> 'correction_id' = ?", correction_id).exists?
    return false if already_finalized

    CanonicalSupersedeService.supersede_video!(legacy_video_id: previous_video_id,
      canonical_asset: asset, reason: "legacy", client: client)
    asset.record_event!("youtube_media_correction_completed", details: {
      "correction_id" => correction_id,
      "previous_video_id" => previous_video_id,
      "corrected_video_id" => asset.video_id,
      "previous_video_privacy" => "unlisted"
    })
    true
  rescue StandardError => error
    Rails.logger.error("YouTube media correction retirement failed (#{error.class}).")
    asset.record_event!("youtube_media_correction_retirement_failed", details: {
      "correction_id" => correction_id,
      "previous_video_id" => previous_video_id,
      "reason_code" => "prior_video_retirement_failed",
      "error_type" => error.class.name
    })
    false
  end

  def queue_republication!(asset:, rationale:)
    raise ArgumentError, "A correction rationale is required." if rationale.blank?

    correction_id = SecureRandom.uuid
    previous_video_id = nil
    PanoramicFlowPillar.with_pillar(surface: "operator", boundary_uri: "youtube://videos.insert/media_correction",
      flow_id: "youtube-publication.v1", actor_kind: "operator", trigger: "operator_media_correction") do
      asset.with_lock do
        asset.reload
        unless asset.processed? && asset.video_id.present?
          raise ArgumentError, "Only a processed asset with a published YouTube video can be corrected."
        end
        raise ArgumentError, "Only public videos can be corrected through this release path." unless asset.privacy == "public"
        raise ArgumentError, "Resolve the existing YouTube upload session before correcting this video." if asset.youtube_upload_session_url.present?
        raise ArgumentError, "Resolve the requested cancellation before correcting this video." if asset.cancel_requested_at
        raise ArgumentError, "Publication review must be cleared before correcting this video." unless asset.editorial_publication_cleared?

        previous_video_id = asset.video_id
        asset.update!(status: :enriched, video_id: nil, youtube_playlist_id: nil,
          error_message: nil, error_context: nil)
        PanoramicTrailService.start!(asset: asset, actor_kind: "operator", intent_id: "correct_published_media",
          trigger: "operator_media_correction", flow_id: "media-publication.v3", point_id: "publication.execute",
          stage: "publication", component: "operator", boundary_uri: "youtube://videos.insert/media_correction")
        asset.record_event!("youtube_media_correction_queued", from_status: "processed", to_status: "enriched",
          details: { "correction_id" => correction_id, "previous_video_id" => previous_video_id,
            "rationale" => rationale.to_s.strip, "source_content_sha256" => asset.content_sha256,
            "source_preserved" => true })
      end

      PublishDispatchJob.perform_later
    end

    { correction_id: correction_id, previous_video_id: previous_video_id, asset_id: asset.id }
  end
end
