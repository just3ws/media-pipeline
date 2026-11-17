# frozen_string_literal: true

class EnhanceDailyActivityReports < ActiveRecord::Migration[8.1]
  def change
    add_column :daily_activity_reports, :report_kind, :string, default: "daily", null: false
    add_column :daily_activity_reports, :trigger, :string, default: "scheduled", null: false
    add_column :daily_activity_reports, :title, :string

    remove_index :daily_activity_reports, :report_date, unique: true
    add_index :daily_activity_reports, :report_date,
              unique: true,
              where: "report_kind = 'daily'",
              name: "index_daily_activity_reports_on_daily_report_date"
    add_index :daily_activity_reports, [:report_kind, :window_ended_at],
              name: "index_daily_activity_reports_on_kind_and_window_end"
  end
end
