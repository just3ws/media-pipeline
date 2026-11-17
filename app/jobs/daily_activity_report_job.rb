# frozen_string_literal: true

class DailyActivityReportJob < ApplicationJob
  queue_as :default

  def perform(date = nil, mode: "daily")
    if mode.to_s == "weekly"
      now = Time.current.in_time_zone(DailyActivityReportService::TIMEZONE)
      DailyActivityReportService.generate_range(
        started_at: now - 7.days,
        ended_at: now,
        title: "Weekly Rollup (#{(now - 7.days).strftime('%b %d')} - #{now.strftime('%b %d, %Y')})",
        trigger: "scheduled"
      )
    else
      target_date = date.present? ? Date.parse(date.to_s) : Date.current
      DailyActivityReportService.generate_report(target_date, fetch_youtube_stats: true)
    end
  end
end
