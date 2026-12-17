# frozen_string_literal: true

class LinkPanoramicBoundaryEventsToRuns < ActiveRecord::Migration[8.1]
  def change
    add_column :panoramic_boundary_events, :panoramic_run_id, :uuid
    add_index :panoramic_boundary_events, :panoramic_run_id
    add_foreign_key :panoramic_boundary_events, :panoramic_runs,
      column: :panoramic_run_id, on_delete: :restrict
  end
end
