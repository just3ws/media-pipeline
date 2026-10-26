# frozen_string_literal: true

class IndexMediaAssetsJob < ApplicationJob
  queue_as :default

  def perform(asset_id = nil)
    if asset_id.present?
      asset = MediaAsset.find_by(id: asset_id)
      AssetVectorIndexService.index_asset!(asset) if asset
    else
      count = AssetVectorIndexService.index_all_unindexed!
      Rails.logger.info("[IndexMediaAssetsJob] Backfilled #{count} unindexed assets with vector embeddings.")
    end
  end
end
