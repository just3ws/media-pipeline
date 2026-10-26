# frozen_string_literal: true

class AddEvergreenToMediaAssets < ActiveRecord::Migration[8.1]
  def change
    add_column :media_assets, :evergreen, :boolean, default: false, null: false
    add_index :media_assets, :evergreen
  end
end
