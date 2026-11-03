# frozen_string_literal: true

require "digest"

class MediaContentIdentityService
  def self.register!(asset, working_file)
    digest = Digest::SHA256.file(working_file).hexdigest
    canonical = MediaAsset.find_by(content_sha256: digest)
    if canonical && canonical.id != asset.id
      asset.update!(status: :duplicate, duplicate_of: canonical, error_message: nil)
      asset.record_event!("duplicate_detected", to_status: "duplicate", details: { "canonical_asset_id" => canonical.id, "reason_code" => "duplicate_content" })
      run_id = PanoramicTrailService.ensure_run!(asset: asset, trigger: "duplicate_detected")
      PanoramicTrailService.checkpoint!(asset: asset, run_id: run_id, point_id: "intake.content_identity", stage: "hydration", component: "media-pipeline", outcome: "duplicate", details: { "reason_code" => "duplicate_content", "disposition" => "duplicate" })
      return false
    end

    return true if canonical&.id == asset.id

    legacy = MediaAsset.where(content_sha256: nil, duplicate_of_id: nil,
      file_size_bytes: File.size(working_file)).where.not(id: asset.id)
      .where.not(status: %w[canceled duplicate]).first
    if legacy
      asset.update!(status: :blocked, error_message: "Content identity review required: same-size legacy asset ##{legacy.id} has no fingerprint.")
      asset.record_event!("legacy_duplicate_review", to_status: "blocked", details: { "candidate_asset_id" => legacy.id, "reason_code" => "legacy_identity_unverified" })
      return false
    end

    asset.update!(content_sha256: digest)
    true
  rescue ActiveRecord::RecordNotUnique
    # Another hydration won the canonical identity while this file was hashed.
    retry
  end
end
