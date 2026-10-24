# frozen_string_literal: true

class MediaTarget < ApplicationRecord
  has_many :media_assets, dependent: :restrict_with_error

  validates :slug, presence: true, uniqueness: true
  validates :playlist_id, presence: true
  validates :series_name, presence: true
end
