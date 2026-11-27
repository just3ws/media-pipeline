# frozen_string_literal: true

class DailyActivityReport < ApplicationRecord
  STATUSES = %w[nominal quota_exhausted attention_needed].freeze
  REPORT_KINDS = %w[daily on_demand].freeze
  TRIGGERS = %w[scheduled catch_up on_demand backfill].freeze

  validates :report_date, presence: true
  validates :report_date, uniqueness: { conditions: -> { where(report_kind: "daily") } }, if: :daily?
  validates :window_started_at, :window_ended_at, :status, :summary_markdown, presence: true
  validates :status, inclusion: { in: STATUSES }
  validates :report_kind, inclusion: { in: REPORT_KINDS }
  validates :trigger, inclusion: { in: TRIGGERS }

  scope :daily, -> { where(report_kind: "daily") }
  scope :on_demand, -> { where(report_kind: "on_demand") }
  scope :chronological, -> { order(window_ended_at: :asc, id: :asc) }
  scope :recent_first, -> { order(window_ended_at: :desc, id: :desc) }

  def daily?
    report_kind == "daily"
  end

  def on_demand?
    report_kind == "on_demand"
  end

  def display_title
    title.presence || (daily? ? "Daily Report (#{report_date})" : "On-Demand Report (#{report_date})")
  end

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

  def video_timings
    details["video_timings"] || []
  end

  def series_summaries
    details["series_summaries"] || {}
  end

  def ephemerality_summary
    details["ephemerality_summary"] || {}
  end

  def patreon_summary
    details["patreon_summary"] || {}
  end

  def host_health
    details["host_health"] || {}
  end

  def hold_summary
    details["hold_summary"] || {}
  end

  def blockage_analysis
    details["blockage_analysis"] || {}
  end

  def datalake_summary
    details["datalake_summary"] || {}
  end

  def slo_summary
    details["slo_summary"] || {}
  end

  def deterministic_findings
    details["deterministic_findings"] || {}
  end

  def attention_ledger
    details["attention_ledger"] || {}
  end

  def error_clusters
    details["error_clusters"] || []
  end

  def youtube_stats_snapshot
    details["youtube_stats_snapshot"] || []
  end

  def downstream_sync
    details["downstream_sync"] || {}
  end

  def ahoy_summary
    details["ahoy_summary"] || {}
  end
end
