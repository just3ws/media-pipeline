# frozen_string_literal: true

class AddPanoramicFlowBoundariesAndErrorOccurrences < ActiveRecord::Migration[8.1]
  def change
    change_table :panoramic_observations, bulk: true do |t|
      t.uuid :observation_uuid, default: -> { "gen_random_uuid()" }, null: false
      t.string :boundary_role
      t.uuid :paired_ingress_id
      t.uuid :causation_id
      t.string :boundary_uri
      t.string :trace_id
      t.string :span_id
    end

    add_index :panoramic_observations, :observation_uuid, unique: true,
      name: "index_panoramic_observations_on_observation_uuid"
    add_index :panoramic_observations, :paired_ingress_id,
      name: "index_panoramic_observations_on_paired_ingress_id"
    add_index :panoramic_observations, :causation_id,
      name: "index_panoramic_observations_on_causation_id"
    add_index :panoramic_observations, :trace_id,
      name: "index_panoramic_observations_on_trace_id"
    add_index :panoramic_observations, [:panoramic_run_id, :boundary_role],
      name: "index_panoramic_observations_on_run_and_boundary_role"

    change_table :panoramic_runs, bulk: true do |t|
      t.uuid :ingress_id
      t.uuid :terminal_observation_id
      t.uuid :causation_id
      t.string :ingress_boundary_uri
      t.string :terminal_boundary_uri
    end

    add_index :panoramic_runs, :ingress_id, name: "index_panoramic_runs_on_ingress_id"
    add_index :panoramic_runs, :causation_id, name: "index_panoramic_runs_on_causation_id"

    create_table :pipeline_error_occurrences, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.references :pipeline_error, null: false, foreign_key: { on_delete: :cascade }
      t.references :media_asset, null: true, foreign_key: { on_delete: :nullify }
      t.uuid :error_uuid, null: false
      t.uuid :panoramic_run_id
      t.uuid :panoramic_journey_id
      t.uuid :paired_ingress_id
      t.uuid :causation_id
      t.string :flow_id
      t.string :checkpoint_id
      t.string :stage
      t.string :boundary_uri
      t.jsonb :code_location, default: {}, null: false
      t.string :trace_id
      t.string :span_id
      t.datetime :occurred_at, null: false
      t.jsonb :context, default: {}, null: false
      t.timestamps
    end

    add_index :pipeline_error_occurrences, :error_uuid, unique: true,
      name: "index_pipeline_error_occurrences_on_error_uuid"
    add_index :pipeline_error_occurrences, :panoramic_run_id,
      name: "index_pipeline_error_occurrences_on_panoramic_run_id"
    add_index :pipeline_error_occurrences, :panoramic_journey_id,
      name: "index_pipeline_error_occurrences_on_panoramic_journey_id"
    add_index :pipeline_error_occurrences, :trace_id,
      name: "index_pipeline_error_occurrences_on_trace_id"
    add_index :pipeline_error_occurrences, :occurred_at,
      name: "index_pipeline_error_occurrences_on_occurred_at"
  end
end
