# frozen_string_literal: true

class AllowNullMediaAssetEventOnPanoramicObservations < ActiveRecord::Migration[8.1]
  def change
    change_column_null :panoramic_observations, :media_asset_event_id, true
  end
end
