# frozen_string_literal: true

class AddOtelCorrelationToAhoy < ActiveRecord::Migration[8.1]
  def change
    add_column :ahoy_visits, :trace_id, :string
    add_column :ahoy_visits, :span_id, :string
    add_index :ahoy_visits, :trace_id

    add_column :ahoy_events, :trace_id, :string
    add_column :ahoy_events, :span_id, :string
    add_index :ahoy_events, :trace_id
  end
end
