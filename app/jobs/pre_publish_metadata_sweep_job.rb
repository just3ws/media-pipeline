# frozen_string_literal: true

# Local zero-quota pre-publication metadata sweeper.
# Normalizes titles and descriptions on pending, hydrating, processing,
# enriched, and blocked assets before PublishMediaAssetJob uploads them.
class PrePublishMetadataSweepJob < ApplicationJob
  queue_as :default

  PRE_PUBLISH_STATUSES = %i[pending hydrating processing enriched blocked].freeze
  GENERIC_PHALANX_TITLE = /\APhalanx duel (?:gameplay )?(?:mechanics|demonstrations)\b/i

  def perform
    swept = 0
    MediaAsset.where(status: PRE_PUBLISH_STATUSES).includes(:media_target).find_each do |asset|
      updates = sweep_updates(asset)
      next if updates.empty?

      asset.update!(updates)
      asset.record_event!("metadata_swept_pre_publish", details: { "fields" => updates.keys.map(&:to_s), "source" => "pre_publish_metadata_sweep" })
      asset.export_sidecar_yaml! if asset.file_path.present?
      swept += 1
    end
    Rails.logger.info("PrePublishMetadataSweepJob: swept #{swept} pre-publish asset(s)") if swept.positive?
    swept
  end

  private

  def sweep_updates(asset)
    cleaned_title = normalize_title(asset)
    cleaned_desc = MediaPublicationContract::Metadata.sweep_description(asset.description)

    updates = {}
    updates[:title] = cleaned_title if cleaned_title.present? && cleaned_title != asset.title
    updates[:description] = cleaned_desc if cleaned_desc != asset.description.to_s
    updates
  end

  def normalize_title(asset)
    raw = MediaPublicationContract::Metadata.sweep_title(
      asset.title.to_s
           .gsub(/\bphalanx\s+duel\b/i, "Phalanx Duel")
           .gsub(/\bcode\s+complete\b/i, "Code Complete")
    )
    if asset.media_target&.slug == "phalanx-duel" && raw.match?(GENERIC_PHALANX_TITLE)
      if (match = asset.filename.to_s.match(/\Aep-(\d+)-([a-z0-9-]+?)(?:-\d{8})?\.[^.]+\z/i))
        ep_num = match[1].to_i
        topic = match[2].tr("-", " ").split.map(&:capitalize).join(" ")
        raw = MediaPublicationContract::Metadata.sweep_title("Phalanx Duel Ep #{ep_num}: #{topic}")
      end
    end
    raw
  end
end
