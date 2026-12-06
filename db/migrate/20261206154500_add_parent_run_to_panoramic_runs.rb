# frozen_string_literal: true

class AddParentRunToPanoramicRuns < ActiveRecord::Migration[8.1]
  def change
    add_column :panoramic_runs, :parent_run_id, :uuid
    add_column :panoramic_runs, :parent_checkpoint_id, :string
    add_index :panoramic_runs, :parent_run_id
    add_foreign_key :panoramic_runs, :panoramic_runs, column: :parent_run_id
  end
end
