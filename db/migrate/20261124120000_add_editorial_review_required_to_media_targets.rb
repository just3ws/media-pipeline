# frozen_string_literal: true

class AddEditorialReviewRequiredToMediaTargets < ActiveRecord::Migration[8.1]
  def change
    add_column :media_targets, :editorial_review_required, :boolean, default: true, null: false
  end
end
