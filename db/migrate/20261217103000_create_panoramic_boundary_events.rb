# frozen_string_literal: true

class CreatePanoramicBoundaryEvents < ActiveRecord::Migration[8.1]
  def change
    create_table :panoramic_boundary_events, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.uuid :event_uuid, null: false
      t.uuid :boundary_pair_id, null: false
      t.string :boundary_role, null: false
      t.string :surface_flow_id
      t.string :surface, null: false
      t.string :boundary_uri, null: false
      t.string :trigger, null: false
      t.string :actor_kind, null: false
      t.string :outcome, null: false
      t.string :error_type
      t.uuid :causation_id
      t.datetime :observed_at, null: false
      t.timestamps
    end

    add_index :panoramic_boundary_events, :event_uuid, unique: true
    add_index :panoramic_boundary_events, :boundary_pair_id
    add_index :panoramic_boundary_events, %i[surface_flow_id boundary_role observed_at],
      name: "index_panoramic_boundary_events_on_flow_role_time"
    add_check_constraint :panoramic_boundary_events,
      "boundary_role IN ('ingress', 'egress', 'error')",
      name: "panoramic_boundary_events_role_check"
  end
end
