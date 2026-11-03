# frozen_string_literal: true

class AddMediaCancellationRequest < ActiveRecord::Migration[8.1]
  def change
    add_column :media_assets, :cancel_requested_at, :datetime
    add_column :media_assets, :cancel_requested_by, :string
    add_column :media_assets, :cancel_reason, :string
  end
end
