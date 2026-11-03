# frozen_string_literal: true

class AddMediaContentIdentity < ActiveRecord::Migration[8.1]
  def change
    add_column :media_assets, :content_sha256, :string
    add_reference :media_assets, :duplicate_of, foreign_key: { to_table: :media_assets }
    add_index :media_assets, :content_sha256, unique: true
  end
end
