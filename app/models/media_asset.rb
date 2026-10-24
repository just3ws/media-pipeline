# frozen_string_literal: true

# == Schema Information
#
# Table name: media_assets
#
#  id                  :integer          not null, primary key
#  description         :text
#  error_context       :text
#  error_message       :text
#  file_path           :string
#  file_size_bytes     :integer
#  filename            :string
#  privacy             :string
#  sidecar_data        :json
#  status              :string
#  tags                :json
#  title               :string
#  transcript_text     :text
#  transcript_vtt      :text
#  created_at          :datetime         not null
#  updated_at          :datetime         not null
#  media_target_id     :integer          not null
#  video_id            :string
#  youtube_playlist_id :string
#
# Indexes
#
#  index_media_assets_on_media_target_id  (media_target_id)
#
# Foreign Keys
#
#  media_target_id  (media_target_id => media_targets.id)
#
class MediaAsset < ApplicationRecord
  include AASM

  belongs_to :media_target

  validates :filename, presence: true
  validates :title, length: { maximum: 100 }, allow_blank: true
  validates :description, length: { maximum: 5000 }, allow_blank: true

  aasm column: :status do
    state :staged
    state :pending, initial: true
    state :processing
    state :uploaded
    state :processed
    state :failed
    state :blocked

    event :queue_for_ingest do
      transitions from: [:staged, :failed, :blocked], to: :pending
    end

    event :begin_processing do
      transitions from: [:pending, :blocked, :failed], to: :processing
    end

    event :mark_uploaded do
      transitions from: :processing, to: :uploaded
    end

    event :complete do
      transitions from: [:processing, :uploaded], to: :processed
    end

    event :block_quota do
      transitions from: :processing, to: :blocked
    end

    event :fail_processing do
      transitions from: [:processing, :pending, :uploaded], to: :failed
    end
  end

  scope :queued, -> { where(status: [:pending, :blocked]).order(created_at: :asc) }
  scope :in_flight, -> { where(status: :processing) }
  scope :completed, -> { where(status: :processed) }
  scope :errored, -> { where(status: :failed) }
end
