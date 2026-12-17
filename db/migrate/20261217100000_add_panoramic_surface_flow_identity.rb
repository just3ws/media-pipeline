# frozen_string_literal: true

class AddPanoramicSurfaceFlowIdentity < ActiveRecord::Migration[8.1]
  def up
    add_column :panoramic_runs, :surface_flow_id, :string
    add_index :panoramic_runs, :surface_flow_id
    add_column :panoramic_observations, :surface_flow_id, :string
    add_column :panoramic_observations, :surface, :string
    add_index :panoramic_observations, %i[surface_flow_id boundary_role], name: "index_panoramic_observations_on_surface_flow_and_role"

    execute <<~SQL
      UPDATE panoramic_runs
      SET surface_flow_id = media_asset_events.details #>> '{pv,surface_flow_id}'
      FROM media_asset_events
      WHERE media_asset_events.event_type = 'panoramic_trail_started'
        AND media_asset_events.details #>> '{pv,run_id}' = panoramic_runs.id::text
        AND NULLIF(media_asset_events.details #>> '{pv,surface_flow_id}', '') IS NOT NULL
    SQL
    execute <<~SQL
      UPDATE panoramic_observations
      SET surface_flow_id = panoramic_runs.surface_flow_id
      FROM panoramic_runs
      WHERE panoramic_observations.panoramic_run_id = panoramic_runs.id
        AND panoramic_observations.surface_flow_id IS NULL
    SQL
  end

  def down
    remove_index :panoramic_observations, name: "index_panoramic_observations_on_surface_flow_and_role"
    remove_column :panoramic_observations, :surface
    remove_column :panoramic_observations, :surface_flow_id
    remove_index :panoramic_runs, :surface_flow_id
    remove_column :panoramic_runs, :surface_flow_id
  end
end
