# frozen_string_literal: true

class MediaAssetVersion < ApplicationRecord
  belongs_to :media_asset

  scope :chronological, -> { order(created_at: :asc) }
  scope :recent, -> { order(created_at: :desc) }
end
