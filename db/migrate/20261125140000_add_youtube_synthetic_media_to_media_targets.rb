# frozen_string_literal: true

class AddYoutubeSyntheticMediaToMediaTargets < ActiveRecord::Migration[8.1]
  def change
    add_column :media_targets, :youtube_contains_synthetic_media, :boolean, default: false, null: false
  end
end
