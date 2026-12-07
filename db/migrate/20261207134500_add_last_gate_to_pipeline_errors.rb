# frozen_string_literal: true

class AddLastGateToPipelineErrors < ActiveRecord::Migration[8.1]
  def change
    add_column :pipeline_errors, :panoramic_last_gate_id, :string
    add_column :pipeline_errors, :panoramic_last_gate_decision, :string
    add_index :pipeline_errors, :panoramic_last_gate_id
  end
end
