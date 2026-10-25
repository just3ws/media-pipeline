# frozen_string_literal: true

class MediaAssetEvent < ApplicationRecord
  belongs_to :media_asset

  validates :event_type, presence: true

  scope :chronological, -> { order(created_at: :asc) }
  scope :recent, -> { order(created_at: :desc) }
end
