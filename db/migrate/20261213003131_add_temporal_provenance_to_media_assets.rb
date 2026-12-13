class AddTemporalProvenanceToMediaAssets < ActiveRecord::Migration[8.1]
  def change
    add_column :media_assets, :temporal_provenance, :jsonb, default: {}, null: false
    add_column :media_assets, :origin_confidence, :integer
    add_index :media_assets, :origin_confidence
  end
end
