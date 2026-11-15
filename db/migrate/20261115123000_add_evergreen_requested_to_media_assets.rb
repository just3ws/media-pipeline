# frozen_string_literal: true

class AddEvergreenRequestedToMediaAssets < ActiveRecord::Migration[8.1]
  def change
    add_column :media_assets, :evergreen_requested, :boolean, default: false, null: false
    add_index :media_assets, :evergreen_requested
    reversible do |direction|
      direction.up do
        execute "UPDATE media_assets SET evergreen_requested = evergreen"
      end
    end
  end
end
