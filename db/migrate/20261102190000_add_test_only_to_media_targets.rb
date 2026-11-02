# frozen_string_literal: true

class AddTestOnlyToMediaTargets < ActiveRecord::Migration[8.1]
  def change
    add_column :media_targets, :test_only, :boolean, default: false, null: false
  end
end
