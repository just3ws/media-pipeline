# frozen_string_literal: true

class ChangeFileSizeBytesToBigintInMediaAssets < ActiveRecord::Migration[8.1]
  def change
    change_column :media_assets, :file_size_bytes, :bigint
  end
end
