# frozen_string_literal: true

class CreatePanoramicRunMeasurements < ActiveRecord::Migration[8.1]
  def change
    add_column :media_targets, :panoramic_flow_id, :string, null: false, default: "media-publication.v1"
    add_column :media_assets, :panoramic_journey_id, :uuid
    reversible do |direction|
      direction.up { execute "UPDATE media_assets SET panoramic_journey_id = gen_random_uuid() WHERE panoramic_journey_id IS NULL" }
    end
    change_column_null :media_assets, :panoramic_journey_id, false
    add_index :media_assets, :panoramic_journey_id, unique: true

    create_table :panoramic_runs, id: :uuid do |t|
      t.references :media_asset, null: false, foreign_key: true
      t.uuid :journey_id, null: false
      t.uuid :correlation_id, null: false
      t.string :workflow_id, null: false
      t.string :flow_id, null: false
      t.integer :contract_version, null: false
      t.string :run_class, null: false, default: "operational"
      t.string :intent_id, null: false
      t.string :actor_kind, null: false
      t.string :trigger, null: false
      t.string :fixture_key
      t.string :code_revision
      t.uuid :baseline_run_id
      t.string :status, null: false, default: "running"
      t.datetime :started_at, null: false
      t.datetime :completed_at
      t.timestamps
    end

    add_foreign_key :panoramic_runs, :panoramic_runs, column: :baseline_run_id
    add_index :panoramic_runs, [:workflow_id, :flow_id, :started_at], name: "index_panoramic_runs_on_workflow_and_start"
    add_index :panoramic_runs, [:run_class, :started_at], name: "index_panoramic_runs_on_class_and_start"
    add_index :panoramic_runs, [:journey_id, :started_at], name: "index_panoramic_runs_on_journey_and_start"

    create_table :panoramic_observations do |t|
      t.references :panoramic_run, type: :uuid, null: false, foreign_key: true
      t.references :media_asset_event, null: false, foreign_key: true, index: { unique: true }
      t.uuid :journey_id, null: false
      t.uuid :correlation_id, null: false
      t.string :checkpoint_id, null: false
      t.string :stage, null: false
      t.string :component, null: false
      t.string :route_id
      t.string :decision
      t.string :reason_code
      t.string :disposition
      t.integer :eligible_count
      t.integer :continued_count
      t.integer :offramp_count
      t.string :outcome, null: false
      t.integer :attempt, null: false, default: 1
      t.decimal :duration_ms, precision: 14, scale: 2
      t.decimal :queue_wait_ms, precision: 14, scale: 2
      t.decimal :time_since_previous_ms, precision: 14, scale: 2
      t.decimal :handoff_latency_ms, precision: 14, scale: 2
      t.datetime :observed_at, null: false
      t.timestamps
    end

    add_index :panoramic_observations, [:checkpoint_id, :observed_at], name: "index_panoramic_observations_on_checkpoint_and_time"
    add_index :panoramic_observations, [:journey_id, :observed_at], name: "index_panoramic_observations_on_journey_and_time"

    create_table :panoramic_slo_evaluations do |t|
      t.string :policy_id, null: false
      t.integer :policy_version, null: false
      t.string :workflow_id, null: false
      t.string :flow_id, null: false
      t.string :checkpoint_id
      t.datetime :window_started_at, null: false
      t.datetime :window_ended_at, null: false
      t.string :state, null: false
      t.integer :sample_count, null: false, default: 0
      t.decimal :observed_value, precision: 14, scale: 4
      t.decimal :target_value, precision: 14, scale: 4
      t.json :details, null: false, default: {}
      t.datetime :alerted_at
      t.timestamps
    end

    add_index :panoramic_slo_evaluations,
      [:policy_id, :policy_version, :window_started_at, :window_ended_at],
      unique: true,
      name: "index_panoramic_slo_evaluations_on_policy_window"
  end
end
