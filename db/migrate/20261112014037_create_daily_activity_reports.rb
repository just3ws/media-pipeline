class CreateDailyActivityReports < ActiveRecord::Migration[8.1]
  def change
    create_table :daily_activity_reports do |t|
      t.date :report_date, null: false
      t.datetime :window_started_at, null: false
      t.datetime :window_ended_at, null: false
      t.integer :published_count, default: 0, null: false
      t.integer :failed_count, default: 0, null: false
      t.integer :blocked_count, default: 0, null: false
      t.integer :quota_spent_units, default: 0, null: false
      t.datetime :rate_limit_hit_at
      t.string :rate_limit_reason
      t.string :status, default: "nominal", null: false
      t.text :summary_markdown, null: false
      t.jsonb :details, default: {}, null: false

      t.timestamps
    end
    add_index :daily_activity_reports, :report_date, unique: true
    add_index :daily_activity_reports, :status
    add_index :daily_activity_reports, :window_started_at
  end
end
