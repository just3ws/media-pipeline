# frozen_string_literal: true

class AddAuditQueryIndexes < ActiveRecord::Migration[8.1]
  def change
    add_index :media_assets, [:status, :updated_at], name: "index_media_assets_on_status_and_updated_at", if_not_exists: true
    add_index :media_asset_events, :event_type, name: "index_media_asset_events_on_event_type", if_not_exists: true
  end
end
