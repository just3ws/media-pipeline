# frozen_string_literal: true

class TranscriptionJob < ApplicationRecord
  SOURCE_KINDS = %w[url upload].freeze
  WHISPER_PROFILES = %w[max-accuracy standard light].freeze
  ARCHIVE_MODES = %w[none audio_only video_and_audio].freeze
  STATUSES = %w[queued running completed failed].freeze

  has_one :panoramic_run, dependent: :nullify

  validates :source_kind, inclusion: { in: SOURCE_KINDS }
  validates :whisper_profile, inclusion: { in: WHISPER_PROFILES }
  validates :archive_mode, inclusion: { in: ARCHIVE_MODES }
  validates :status, inclusion: { in: STATUSES }
  validate :source_present

  scope :recent_first, -> { order(created_at: :desc, id: :desc) }

  def display_title
    title.presence || source_filename.presence || source_url.presence || "Transcription ##{id}"
  end

  def panoramic_observations
    return PanoramicObservation.none unless panoramic_run_id

    PanoramicObservation.where(panoramic_run_id: panoramic_run_id).order(:observed_at, :id)
  end

  private

  def source_present
    if source_kind == "url" && source_url.blank?
      errors.add(:source_url, "must be provided for URL transcriptions")
    elsif source_kind == "upload" && source_filename.blank?
      errors.add(:source_filename, "must be provided for uploaded files")
    end
  end
end
