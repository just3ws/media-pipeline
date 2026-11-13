# frozen_string_literal: true

require "digest"

class MediaContentIdentityService
  DUPLICATE_SUFFIX_REGEX = /\s*(?:\(\d+\)|\bcopy(?:\s+\d+)?)(?=\.[^.]+$)/i

  class << self
    def canonical_filename(filename)
      File.basename(filename.to_s).sub(DUPLICATE_SUFFIX_REGEX, "")
    end

    def duplicate_copy_filename?(filename)
      File.basename(filename.to_s).match?(DUPLICATE_SUFFIX_REGEX)
    end

    def local_file_readable?(path, expected_size: nil)
      return false if path.blank? || !File.file?(path)

      stat = File.stat(path)
      return false unless stat.size.positive?
      return false if expected_size.to_i.positive? && stat.size != expected_size.to_i
      return false if stat.blocks.zero? && path.to_s.include?("CloudStorage")

      true
    rescue Errno::ENOENT, Errno::EACCES, StandardError
      false
    end

    def register!(asset, working_file)
      digest = Digest::SHA256.file(working_file).hexdigest
      size = File.size(working_file)

      canonical = MediaAsset.where(content_sha256: digest)
                            .where.not(id: asset.id)
                            .where.not(status: %w[canceled duplicate])
                            .first
      if canonical
        if (canonical_rank(asset) <=> canonical_rank(canonical)) == 1 && canonical.video_id.blank?
          promote_to_canonical!(asset, canonical, digest)
          return true
        end

        flag_duplicate!(asset, canonical)
        return false
      end

      if asset.content_sha256 == digest
        resolve_same_size_candidates!(asset, digest, size)
        return true
      end

      outcome = resolve_same_size_candidates!(asset, digest, size)
      return false if outcome == :blocked || outcome == :duplicate

      asset.update!(content_sha256: digest)
      true
    rescue ActiveRecord::RecordNotUnique
      # Another hydration won the canonical identity while this file was hashed.
      retry
    end

    def flag_duplicate!(asset, canonical)
      asset.update!(status: :duplicate, duplicate_of: canonical, error_message: nil, error_context: nil)
      asset.record_event!("duplicate_detected", to_status: "duplicate", details: {
        "canonical_asset_id" => canonical.id,
        "reason_code" => "duplicate_content"
      })
      run_id = PanoramicTrailService.ensure_run!(asset: asset, trigger: "duplicate_detected")
      PanoramicTrailService.checkpoint!(
        asset: asset,
        run_id: run_id,
        point_id: "intake.content_identity",
        stage: "hydration",
        component: "media-pipeline",
        outcome: "duplicate",
        details: { "reason_code" => "duplicate_content", "disposition" => "duplicate" }
      )
    end

    private

    def resolve_same_size_candidates!(asset, digest, size)
      return :ok unless size.to_i.positive?

      candidates = MediaAsset.where(content_sha256: nil, duplicate_of_id: nil, file_size_bytes: size)
                             .where.not(id: asset.id)
                             .where.not(status: %w[canceled duplicate])
                             .order(:id)
                             .to_a

      candidates.each do |candidate|
        if local_file_readable?(candidate.file_path, expected_size: size)
          cand_digest = Digest::SHA256.file(candidate.file_path).hexdigest
          if cand_digest != digest
            candidate.update_column(:content_sha256, cand_digest)
            next
          end

          if (canonical_rank(candidate) <=> canonical_rank(asset)) == 1
            candidate.update_column(:content_sha256, digest)
            flag_duplicate!(asset, candidate)
            return :duplicate
          else
            asset.update!(content_sha256: digest) unless asset.content_sha256 == digest
            flag_duplicate!(candidate, asset)
            next
          end
        end

        # Un-hydrated or un-enriched siblings in early intake states are not legacy assets;
        # let the currently hydrating asset claim the digest so the sibling marks itself duplicate when hydrated.
        next unless legacy_candidate?(candidate)

        if canonical_filename(candidate.filename) == canonical_filename(asset.filename)
          candidate.update_column(:content_sha256, digest)
          flag_duplicate!(asset, candidate)
          return :duplicate
        end

        asset.update!(
          status: :blocked,
          content_sha256: digest,
          error_message: "Content identity review required: same-size legacy asset ##{candidate.id} has no fingerprint."
        )
        asset.record_event!("legacy_duplicate_review", to_status: "blocked", details: {
          "candidate_asset_id" => candidate.id,
          "reason_code" => "legacy_identity_unverified"
        })
        return :blocked
      end

      :ok
    end

    def legacy_candidate?(candidate)
      return true if %w[processed uploaded publishing enriched enriching processing].include?(candidate.status)
      return true if candidate.video_id.present? || candidate.transcript_text.present?
      return false if %w[staged hydrating].include?(candidate.status)
      return false if candidate.blocked? && candidate.error_message.to_s.include?("has no fingerprint")

      # An un-hydrated pending record that has no file_path on disk in specs or legacy DB rows
      candidate.pending? && candidate.file_path.blank?
    end

    def canonical_rank(asset)
      [
        (asset.processed? || asset.uploaded? || asset.publishing? || asset.video_id.present?) ? 1 : 0,
        asset.sidecar_data.to_h.dig("title_review", "status") == "approved" ? 1 : 0,
        (asset.enriched? || (asset.transcript_text.present? && asset.transcript_vtt.present?)) ? 1 : 0,
        duplicate_copy_filename?(asset.filename) ? 0 : 1,
        -asset.id.to_i
      ]
    end

    def promote_to_canonical!(asset, previous_canonical, digest)
      MediaAsset.transaction do
        previous_canonical.update_column(:content_sha256, nil)
        asset.update!(content_sha256: digest)
        flag_duplicate!(previous_canonical, asset)
      end
    end
  end
end
