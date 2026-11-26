# frozen_string_literal: true

class YoutubeVideoSnapshot < ApplicationRecord
  belongs_to :youtube_video

  validates :captured_on, presence: true, uniqueness: { scope: :youtube_video_id }

  scope :recent_first, -> { order(captured_on: :desc, id: :desc) }
end
