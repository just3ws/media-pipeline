# frozen_string_literal: true

class AddMediaAssetsCountToMediaTargets < ActiveRecord::Migration[8.1]
  def change
    add_column :media_targets, :media_assets_count, :integer, default: 0, null: false

    reversible do |dir|
      dir.up do
        MediaTarget.reset_column_information
        MediaTarget.find_each do |target|
          MediaTarget.reset_counters(target.id, :media_assets)
        end
      end
    end
  end
end
