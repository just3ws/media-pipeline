# frozen_string_literal: true

class YoutubePlaylist < ApplicationRecord
  belongs_to :media_target, optional: true

  validates :playlist_id, presence: true, uniqueness: true

  def contains_video?(video_id)
    Array(video_ids).include?(video_id.to_s)
  end
end
