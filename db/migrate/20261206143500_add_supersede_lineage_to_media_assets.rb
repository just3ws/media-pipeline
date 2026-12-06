# frozen_string_literal: true

class AddSupersedeLineageToMediaAssets < ActiveRecord::Migration[8.1]
  def change
    add_reference :media_assets, :superseded_by, foreign_key: { to_table: :media_assets }, index: true
    add_column :media_assets, :superseded_reason, :string
    add_column :media_assets, :canonical_slot, :string
    add_index :media_assets, :canonical_slot
  end
end
