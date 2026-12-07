# frozen_string_literal: true

class CreatePipelineErrors < ActiveRecord::Migration[8.1]
  def change
    create_table :pipeline_errors do |t|
      t.string :fingerprint, null: false
      t.string :exception_class, null: false
      t.text :message, null: false
      t.jsonb :app_backtrace, null: false, default: []
      t.string :source, null: false, default: "application"
      t.string :severity, null: false, default: "error"
      t.boolean :handled, null: false, default: false
      t.integer :occurrences_count, null: false, default: 1
      t.datetime :first_seen_at, null: false
      t.datetime :last_seen_at, null: false
      t.datetime :resolved_at
      t.string :last_trace_id
      t.string :last_span_id
      t.string :panoramic_run_id
      t.string :panoramic_journey_id
      t.string :panoramic_correlation_id
      t.string :panoramic_flow_id
      t.string :panoramic_point_id
      t.string :panoramic_stage
      t.bigint :media_asset_id
      t.jsonb :last_context, null: false, default: {}
      t.timestamps
    end

    add_index :pipeline_errors, :fingerprint, unique: true
    add_index :pipeline_errors, :last_seen_at
    add_index :pipeline_errors, :resolved_at
    add_index :pipeline_errors, :panoramic_run_id
    add_index :pipeline_errors, :panoramic_journey_id
    add_index :pipeline_errors, :media_asset_id
  end
end
