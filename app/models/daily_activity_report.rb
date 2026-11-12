# frozen_string_literal: true

class DailyActivityReport < ApplicationRecord
  STATUSES = %w[nominal quota_exhausted attention_needed].freeze

  validates :report_date, presence: true, uniqueness: true
  validates :window_started_at, :window_ended_at, :status, :summary_markdown, presence: true
  validates :status, inclusion: { in: STATUSES }

  scope :chronological, -> { order(report_date: :asc) }
  scope :recent_first, -> { order(report_date: :desc) }

  def rate_limit_hit?
    rate_limit_hit_at.present?
  end

  def nominal?
    status == "nominal"
  end

  def quota_exhausted?
    status == "quota_exhausted"
  end

  def attention_needed?
    status == "attention_needed"
  end

  def published_assets
    details["published_assets"] || []
  end

  def failures
    details["failures"] || []
  end

  def quota_activity
    details["quota_activity"] || {}
  end

  def queue_snapshot
    details["queue_snapshot"] || {}
  end

  def lifecycle_counts
    details["overnight_lifecycle_counts"] || {}
  end
end
