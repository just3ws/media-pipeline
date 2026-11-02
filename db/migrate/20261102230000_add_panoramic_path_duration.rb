# frozen_string_literal: true

class AddPanoramicPathDuration < ActiveRecord::Migration[8.1]
  def change
    add_column :panoramic_runs, :path_duration_ms, :decimal, precision: 14, scale: 2
  end
end
