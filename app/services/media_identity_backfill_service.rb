# frozen_string_literal: true

require "digest"
require "open3"

class MediaIdentityBackfillService
  def self.call
    report = Hash.new(0)
    MediaAsset.where(content_sha256: nil, duplicate_of_id: nil).order(:id).find_each do |asset|
      path = asset.file_path.to_s
      if path.blank?
        report[:remote_only_record] += 1
        next
      end
      unless File.file?(path)
        report[:missing] += 1
        next
      end
      file_stat = File.stat(path)
      if file_stat.blocks.zero? || file_provider_dataless?(path)
        report[:online_only] += 1
        next
      end
      if %w[hydrating processing enriching publishing uploaded].include?(asset.status)
        report[:active] += 1
        next
      end

      digest = Digest::SHA256.file(path).hexdigest
      canonical = MediaAsset.find_by(content_sha256: digest)
      asset.with_lock do
        next if asset.content_sha256.present? || asset.duplicate_of_id.present?

        if canonical && canonical.id != asset.id
          # Historical publication is evidence, not permission to remove a video.
          asset.update!(duplicate_of: canonical)
          asset.record_event!("historical_duplicate_identified", details: { "canonical_asset_id" => canonical.id, "video_id_preserved" => asset.video_id.present? })
          report[:duplicates] += 1
        else
          asset.update!(content_sha256: digest)
          asset.record_event!("content_identity_backfilled", details: { "algorithm" => "sha256", "source" => "resident_master" })
          report[:fingerprinted] += 1
        end
      end
    rescue Errno::ENOENT, Errno::EACCES
      report[:unavailable] += 1
    end
    report
  end

  def self.file_provider_dataless?(path)
    return false unless RUBY_PLATFORM.include?("darwin")

    flags, status = Open3.capture2("stat", "-f", "%Sf", path)
    !status.success? || flags.include?("dataless")
  end
  private_class_method :file_provider_dataless?
end
