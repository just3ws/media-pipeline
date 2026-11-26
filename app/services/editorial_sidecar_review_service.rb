# frozen_string_literal: true

require "digest"
require "json"

class EditorialSidecarReviewService
  REVIEWER = "verified editorial sidecar v1".freeze
  PURPOSE = "media-editorial-review-v1".freeze
  TIERS = %i[curated_vault solo_desk].freeze
  REVIEW_FIELDS = %w[decision recording_quality consent_status rights_status sensitive_content_status metadata_approved rationale].freeze
  MAX_MANIFEST_BYTES = 256.kilobytes
  MAX_COMPANION_BYTES = 8.megabytes

  # A trusted producer calls this after approving the exact recording and metadata.
  # Store the returned token in editorial_review_attestation in the manifest.
  def attest(target:, video_path:, title:, review:)
    raise ArgumentError, "Target is outside the sidecar review policy." unless TIERS.include?(target.editorial_tier)

    review = review.stringify_keys.slice(*REVIEW_FIELDS)
    draft = EditorialReview.new(review)
    unless draft.publication_cleared? && draft.rationale.present? && title.present?
      raise ArgumentError, "Sidecar attestation requires a title and completed editorial review."
    end

    bindings = companion_hashes(video_path)
    raise ArgumentError, "The metadata and caption companions must be present." unless bindings

    verifier.generate(bindings.merge("target" => target.slug, "title" => title, "review" => review,
      "video_sha256" => Digest::SHA256.file(video_path).hexdigest), purpose: PURPOSE)
  end

  def clear!(asset, auto_grade:)
    return false unless TIERS.include?(asset.media_target.editorial_tier) && passing_grade?(auto_grade)
    return false unless asset.sidecar_data.to_h.dig("title_review", "status") == "approved"
    return false if asset.content_sha256.blank? || asset.transcript_vtt.blank?

    payload, token = verified_evidence(asset)
    return false unless payload && payload["title"] == asset.title &&
      payload["vtt_sha256"] == Digest::SHA256.hexdigest(asset.transcript_vtt)

    asset.with_lock do
      return false if !asset.processing? || asset.cancel_requested_at || asset.editorial_review
      return false unless asset.content_sha256 == payload["video_sha256"] && asset.title == payload["title"] &&
        asset.sidecar_data.to_h.dig("title_review", "status") == "approved" &&
        Digest::SHA256.hexdigest(asset.transcript_vtt.to_s) == payload["vtt_sha256"]

      review = asset.build_editorial_review(payload.fetch("review").slice(*REVIEW_FIELDS))
      return false unless review.publication_cleared?

      review.update!(reviewer: REVIEWER, reviewed_at: Time.current)
      asset.record_event!("editorial_review_completed", details: {
        "reviewer" => REVIEWER, "video_sha256" => payload["video_sha256"], "vtt_sha256" => payload["vtt_sha256"],
        "title_sha256" => Digest::SHA256.hexdigest(payload["title"]), "target" => payload["target"],
        "attestation_sha256" => Digest::SHA256.hexdigest(token), "editorial_review_id" => review.id
      })
    end
    true
  rescue JSON::ParserError, SystemCallError, IOError, ActiveRecord::RecordInvalid
    false
  end

  def transcript_for(asset)
    return unless TIERS.include?(asset.media_target.editorial_tier) && asset.editorial_review.nil?

    payload, = verified_evidence(asset)
    return unless payload

    path = companion_path(asset.file_path, ".vtt", MAX_COMPANION_BYTES)
    captions = File.binread(path, MAX_COMPANION_BYTES + 1).force_encoding(Encoding::UTF_8) if path
    return unless captions&.valid_encoding? && Digest::SHA256.hexdigest(captions) == payload["vtt_sha256"]

    text = ClipMontageBuilderService.parse_vtt_cues(captions).pluck(:text).join(" ")
    { vtt: captions, text: text, title: payload["title"] } if text.present?
  rescue ArgumentError, JSON::ParserError, SystemCallError, IOError
    nil
  end

  def self.reviewed_media_matches?(asset, video_path)
    return true unless asset.editorial_review&.reviewer == REVIEWER

    catalog_evidence_current?(asset) && asset.content_sha256 == Digest::SHA256.file(video_path).hexdigest
  end

  def self.catalog_evidence_current?(asset)
    event = asset.media_asset_events.where(event_type: "editorial_review_completed").reorder(id: :desc).first
    details = event&.details.to_h
    details["editorial_review_id"] == asset.editorial_review.id && details["target"] == asset.media_target.slug &&
      details["title_sha256"] == Digest::SHA256.hexdigest(asset.title.to_s) &&
      details["vtt_sha256"] == Digest::SHA256.hexdigest(asset.transcript_vtt.to_s) &&
      asset.content_sha256.present? && details["video_sha256"] == asset.content_sha256
  end

  private

  def verified_evidence(asset)
    return if asset.content_sha256.blank?

    token = manifest_token(asset.file_path)
    payload = verifier.verified(token, purpose: PURPOSE) if token
    return unless payload.is_a?(Hash) && payload["target"] == asset.media_target.slug &&
      payload["title"].is_a?(String) && payload["video_sha256"] == asset.content_sha256 && payload["review"].is_a?(Hash)

    bindings = companion_hashes(asset.file_path)
    [payload, token] if bindings && payload.slice(*bindings.keys) == bindings
  end

  def passing_grade?(grade)
    grade.is_a?(Hash) && grade["error"].blank? && %w[good warn].include?(grade.dig("overall", "score")) &&
      grade.dig("audio", "track_count").to_i.positive? && grade.dig("audio", "integrated_lufs").is_a?(Numeric)
  end

  def verifier
    Rails.application.message_verifier(PURPOSE)
  end

  def manifest_token(path)
    manifest = companion_path(path, ".manifest.json", MAX_MANIFEST_BYTES)
    return unless manifest

    payload = JSON.parse(File.read(manifest, MAX_MANIFEST_BYTES + 1))
    payload["editorial_review_attestation"] if payload.is_a?(Hash) && payload["editorial_review_attestation"].is_a?(String)
  end

  def companion_hashes(path)
    metadata = companion_path(path, ".metadata.json", MAX_COMPANION_BYTES)
    captions = companion_path(path, ".vtt", MAX_COMPANION_BYTES)
    return unless metadata && captions

    { "metadata_sha256" => Digest::SHA256.file(metadata).hexdigest, "vtt_sha256" => Digest::SHA256.file(captions).hexdigest }
  end

  def companion_path(video_path, extension, max_bytes)
    sidecar = video_path.to_s.sub(/\.[^.\/]+\z/, "") + extension
    if !File.symlink?(sidecar) && File.file?(sidecar) && File.size(sidecar).between?(1, max_bytes) && File.stat(sidecar).blocks.positive?
      sidecar
    end
  end
end
