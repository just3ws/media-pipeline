# frozen_string_literal: true

class CreateMediaAssetHistory < ActiveRecord::Migration[8.1]
  def change
    add_column :media_assets, :original_filename, :string
    add_column :media_assets, :duration_seconds, :float

    create_table :media_asset_events do |t|
      t.references :media_asset, null: false, foreign_key: true
      t.string :event_type, null: false
      t.string :from_status
      t.string :to_status
      t.integer :duration_ms
      t.json :details
      t.datetime :created_at, null: false
    end

    add_index :media_asset_events, [:media_asset_id, :created_at]

    create_table :media_asset_versions do |t|
      t.references :media_asset, null: false, foreign_key: true
      t.string :title
      t.text :description
      t.json :tags
      t.text :social_copy
      t.text :lessons_learned
      t.string :privacy
      t.string :source, default: "manual_edit"
      t.datetime :created_at, null: false
    end

    add_index :media_asset_versions, [:media_asset_id, :created_at]
  end
end
