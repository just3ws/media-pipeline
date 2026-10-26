# frozen_string_literal: true

class CreateMediaAssetChunks < ActiveRecord::Migration[8.1]
  def change
    enable_extension "vector"

    add_column :media_assets, :embedding, :vector, limit: 768

    create_table :media_asset_chunks do |t|
      t.references :media_asset, null: false, foreign_key: true
      t.integer :chunk_index, null: false
      t.float :start_seconds
      t.float :end_seconds
      t.text :content, null: false
      t.vector :embedding, limit: 768
      t.virtual :search_vector, type: :tsvector, as: "to_tsvector('english', coalesce(content, ''))", stored: true
      t.timestamps
    end

    add_index :media_assets, :embedding, using: :hnsw, opclass: :vector_cosine_ops
    add_index :media_asset_chunks, [:media_asset_id, :chunk_index], unique: true
    add_index :media_asset_chunks, :embedding, using: :hnsw, opclass: :vector_cosine_ops
    add_index :media_asset_chunks, :search_vector, using: :gin
  end
end
