# frozen_string_literal: true

class MediaAsset < ApplicationRecord
  belongs_to :media_target

  enum :status, {
    staged: "staged",
    pending: "pending",
    processing: "processing",
    uploaded: "uploaded",
    processed: "processed",
    failed: "failed",
    blocked: "blocked"
  }, default: :pending

  validates :filename, presence: true
  validates :title, length: { maximum: 100 }, allow_blank: true
  validates :description, length: { maximum: 5000 }, allow_blank: true

  scope :queued, -> { where(status: [:pending, :blocked]).order(created_at: :asc) }
  scope :in_flight, -> { where(status: :processing) }
  scope :completed, -> { where(status: :processed) }
  scope :errored, -> { where(status: :failed) }
end
