# frozen_string_literal: true

require "rails_helper"

RSpec.describe DailyActivityReport, type: :model do
  describe "validations" do
    subject(:report) do
      described_class.new(
        report_date: Date.current,
        window_started_at: 24.hours.ago,
        window_ended_at: Time.current,
        status: "nominal",
        published_count: 3,
        quota_spent_units: 3200,
        summary_markdown: "# Summary"
      )
    end

    it "is valid with valid attributes" do
      expect(report).to be_valid
    end

    it "validates presence of report_date" do
      report.report_date = nil
      expect(report).not_to be_valid
      expect(report.errors[:report_date]).to be_present
    end

    it "validates uniqueness of report_date" do
      report.save!
      duplicate = described_class.new(
        report_date: report.report_date,
        window_started_at: 24.hours.ago,
        window_ended_at: Time.current,
        status: "nominal",
        summary_markdown: "# Duplicate"
      )
      expect(duplicate).not_to be_valid
      expect(duplicate.errors[:report_date]).to include("has already been taken")
    end

    it "validates presence of window timestamps" do
      report.window_started_at = nil
      expect(report).not_to be_valid
    end
  end

  describe "helper methods" do
    let(:report) do
      described_class.create!(
        report_date: Date.new(2026, 11, 10),
        window_started_at: Time.zone.parse("2026-11-09 06:00:00 CST"),
        window_ended_at: Time.zone.parse("2026-11-10 06:00:00 CST"),
        status: "quota_exhausted",
        published_count: 5,
        quota_spent_units: 10_050,
        rate_limit_hit_at: Time.zone.parse("2026-11-09 18:00:00 CST"),
        rate_limit_reason: "Daily quota exceeded",
        summary_markdown: "# Activity Report",
        details: {
          "published_assets" => [
            { "id" => 123, "title" => "Episode 1", "video_id" => "abc" }
          ],
          "quota_activity" => {
            "total_spent_units" => 10_050
          },
          "queue_snapshot" => {
            "staged" => 0,
            "pending" => 2
          }
        }
      )
    end

    it "correctly identifies when rate limit was hit" do
      expect(report.rate_limit_hit?).to be true
    end

    it "returns published_assets from details" do
      expect(report.published_assets.size).to eq(1)
      expect(report.published_assets.first["title"]).to eq("Episode 1")
    end

    it "returns quota_activity from details" do
      expect(report.quota_activity["total_spent_units"]).to eq(10_050)
    end

    it "returns queue_snapshot from details" do
      expect(report.queue_snapshot["pending"]).to eq(2)
    end
  end
end
