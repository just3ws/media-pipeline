# frozen_string_literal: true

class ValidateSyncStateJob < ApplicationJob
  queue_as :default

  def perform(media_asset_id = nil, limit: 100)
    tracer = OpenTelemetry.tracer_provider.tracer("media-pipeline")
    tracer.in_span("sync.validate") do |span|
      if media_asset_id.present?
        asset = MediaAsset.find_by(id: media_asset_id)
        return unless asset

        span.set_attribute("asset.id", asset.id)
        span.set_attribute("asset.video_id", asset.video_id.to_s)
        res = SyncValidatorService.validate_asset(asset)
        span.set_attribute("sync.status", res[:status].to_s)
        Rails.logger.info("ValidateSyncStateJob: Validated asset #{asset.id} (#{res[:status]})")
        res
      else
        span.set_attribute("sync.batch", true)
        results = SyncValidatorService.validate_all(limit: limit)
        Rails.logger.info("ValidateSyncStateJob: Batch validated #{results.inspect}")
        results
      end
    end
  end
end
