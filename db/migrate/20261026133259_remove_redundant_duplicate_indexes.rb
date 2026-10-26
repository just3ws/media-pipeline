# frozen_string_literal: true

class RemoveRedundantDuplicateIndexes < ActiveRecord::Migration[8.1]
  def change
    remove_index :media_asset_chunks, name: "index_media_asset_chunks_on_media_asset_id", column: :media_asset_id, if_exists: true
    remove_index :media_asset_events, name: "index_media_asset_events_on_media_asset_id", column: :media_asset_id, if_exists: true
    remove_index :media_asset_versions, name: "index_media_asset_versions_on_media_asset_id", column: :media_asset_id, if_exists: true
  end
end
