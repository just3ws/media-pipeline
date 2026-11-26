# frozen_string_literal: true

class YoutubeVideo < ApplicationRecord
  belongs_to :media_asset, optional: true
  has_many :snapshots, class_name: "YoutubeVideoSnapshot", dependent: :destroy

  validates :video_id, presence: true, uniqueness: true

  scope :present_on_youtube, -> { where(missing_on_youtube_at: nil) }
  scope :missing_on_youtube, -> { where.not(missing_on_youtube_at: nil) }
  scope :unlinked, -> { where(media_asset_id: nil) }
  scope :by_views, -> { order(view_count: :desc, id: :desc) }

  def youtube_url
    "https://youtu.be/#{video_id}"
  end

  def drift_against_asset(asset = media_asset)
    return [] unless asset

    diffs = []
    diffs << "title" if asset.title.present? && title.present? && asset.title != title
    diffs << "description" if asset.description.present? && description.present? && asset.description != description
    diffs << "privacy" if asset.privacy.present? && privacy_status.present? && asset.privacy != privacy_status
    if asset.youtube_playlist_id.present? && playlist_ids.present? && !playlist_ids.include?(asset.youtube_playlist_id)
      diffs << "playlist"
    end
    diffs
  end
end
