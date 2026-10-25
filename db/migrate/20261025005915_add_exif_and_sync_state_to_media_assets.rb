# frozen_string_literal: true

class AddExifAndSyncStateToMediaAssets < ActiveRecord::Migration[8.1]
  def change
    add_column :media_assets, :latitude, :decimal, precision: 10, scale: 6
    add_column :media_assets, :longitude, :decimal, precision: 10, scale: 6
    add_column :media_assets, :altitude, :float
    add_column :media_assets, :recorded_at, :datetime
    add_column :media_assets, :exif_metadata, :json
    add_column :media_assets, :sync_state, :string, default: "pending_verification"
    add_column :media_assets, :sync_details, :json

    add_index :media_assets, [:latitude, :longitude]
    add_index :media_assets, :sync_state
  end
end
