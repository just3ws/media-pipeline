# frozen_string_literal: true

class DailyActivityReportJob < ApplicationJob
  queue_as :default

  def perform(date = nil)
    target_date = date.present? ? Date.parse(date.to_s) : Date.current
    DailyActivityReportService.generate_report(target_date, fetch_youtube_stats: true)
  end
end
