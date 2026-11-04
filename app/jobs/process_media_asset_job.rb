# frozen_string_literal: true

# Compatibility shim for legacy callers (GraphQL retryAsset, OperationsController#requeue,
# and RetroactiveEnrichmentService). Routes unenriched assets to EnrichMediaAssetJob
# and enriched assets to PublishMediaAssetJob.
class ProcessMediaAssetJob < ApplicationJob
  queue_as :media_processing
  limits_concurrency to: PipelineConfigService.concurrency_limit, key: ->(_asset_id) { PipelineConfigService.concurrency_key }

  class StagingDeferred < MediaStaging::StagingDeferred; end

  def perform(asset_id)
    asset = MediaAsset.find_by(id: asset_id)
    return if asset && (asset.canceled? || asset.duplicate?)
    return if asset&.cancel_requested_at
    return unless asset

    if asset.processed?
      Rails.logger.info("ProcessMediaAssetJob (Shim): Asset #{asset.id} already processed.")
      return
    end

    if asset.enriched?
      Rails.logger.info("ProcessMediaAssetJob (Shim): Routing Asset #{asset.id} to PublishMediaAssetJob.")
      PublishMediaAssetJob.perform_later(asset.id)
    else
      Rails.logger.info("ProcessMediaAssetJob (Shim): Routing Asset #{asset.id} to EnrichMediaAssetJob.")
      EnrichMediaAssetJob.perform_now(asset.id)
    end
  end

  # Expose private helper wrappers for RetroactiveEnrichmentService compatibility
  def extract_audio(video_path)
    EnrichMediaAssetJob.new.send(:extract_audio, video_path)
  end

  def transcribe_audio(wav_path, target)
    EnrichMediaAssetJob.new.send(:transcribe_audio, wav_path, target)
  end
end
