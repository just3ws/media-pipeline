# frozen_string_literal: true

require "rails_helper"

RSpec.describe DailyActivityReportService do
  let(:target_date) { Date.new(2026, 11, 10) }
  let(:test_reports_dir) { Rails.root.join("tmp/test_daily_reports") }

  before do
    FileUtils.rm_rf(test_reports_dir)
    allow(PipelineConfigService).to receive(:daily_reports_dir).and_return(test_reports_dir.to_s)
  end

  after do
    FileUtils.rm_rf(test_reports_dir)
  end

  describe ".generate_report" do
    it "creates and persists a daily activity report in database and disk" do
      report = described_class.generate_report(target_date)

      expect(report).to be_persisted
      expect(report.report_date).to eq(target_date)
      expect(report.window_started_at).to be_present
      expect(report.window_ended_at).to be_present
      expect(report.summary_markdown).to include("Daily Activity Report")

      # Disk persistence
      md_path = test_reports_dir.join("report-2026-11-10.md")
      json_path = test_reports_dir.join("report-2026-11-10.json")
      expect(File.exist?(md_path)).to be true
      expect(File.exist?(json_path)).to be true
    end

    it "identifies published assets within the 24-hour observation window" do
      target = MediaTarget.create!(
        slug: "ramblin-amblin",
        series_name: "Ramblin' & Amblin'",
        playlist_id: "PL123"
      )

      window_start = Time.find_zone("America/Chicago").local(2026, 11, 9, 6, 0, 0)
      published_time = window_start + 4.hours

      asset = MediaAsset.create!(
        filename: "VID_20261109_100000.mp4",
        title: "Test Episode | R&A",
        media_target: target,
        status: :processed,
        video_id: "yt_test_123",
        duration_seconds: 300,
        published_at: published_time
      )

      report = described_class.generate_report(target_date)
      expect(report.published_count).to eq(1)
      expect(report.published_assets.first["id"]).to eq(asset.id)
      expect(report.published_assets.first["video_id"]).to eq("yt_test_123")
    end

    it "updates an existing report rather than duplicating when regenerated" do
      described_class.generate_report(target_date)
      expect do
        described_class.generate_report(target_date)
      end.not_to change(DailyActivityReport, :count)
    end

    it "returns a daily report saved by another generator during collection" do
      service = described_class.new(date: target_date, trigger: "scheduled")
      catch_up_report = nil
      allow(service).to receive(:build_markdown_report).and_wrap_original do |build, *args|
        catch_up_report = described_class.generate_report(target_date, trigger: "catch_up")
        build.call(*args)
      end

      expect(service.generate).to eq(catch_up_report)
      expect(DailyActivityReport.daily.where(report_date: target_date).count).to eq(1)
      expect(test_reports_dir.join("report-2026-11-10.md").read).to eq(catch_up_report.summary_markdown)
    end
  end

  describe ".backfill" do
    it "generates reports for multiple days" do
      reports = described_class.backfill(days: 3, end_date: target_date)
      expect(reports.size).to eq(4) # 3 days back + target date
      expect(DailyActivityReport.count).to be >= 4
    end
  end

  describe ".generate_range and .ensure_current!" do
    it "persists an on-demand range report without colliding with daily uniqueness" do
      described_class.generate_report(target_date)
      on_demand = described_class.generate_range(
        started_at: target_date.beginning_of_day,
        ended_at: target_date.end_of_day,
        title: "Custom Window"
      )

      expect(on_demand).to be_persisted
      expect(on_demand.report_kind).to eq("on_demand")
      expect(on_demand.trigger).to eq("on_demand")
      expect(on_demand.deterministic_findings).to have_key("went_well")
      expect(on_demand.ephemerality_summary).to have_key("next_expirations")
    end

    it "catches up missing current-cycle daily report via ensure_current!" do
      zone = ActiveSupport::TimeZone[described_class::TIMEZONE]
      morning_now = zone.local(2026, 11, 17, 9, 30, 0)

      report = described_class.ensure_current!(now: morning_now)
      expect(report).to be_persisted
      expect(report.report_date).to eq(Date.new(2026, 11, 17))
      expect(report.trigger).to eq("catch_up")
    end

    it "captures YouTube stats snapshots and deltas when fetch_youtube_stats is true" do
      target = MediaTarget.create!(slug: "ramblin-amblin", series_name: "Ramblin' & Amblin'", playlist_id: "PL123")
      MediaAsset.create!(
        filename: "VID_STATS.mp4",
        title: "Stats Episode",
        media_target: target,
        status: :processed,
        privacy: "public",
        video_id: "yt_stats_1",
        published_at: target_date.beginning_of_day
      )

      fake_client = instance_double(YoutubeClient)
      allow(YoutubeClient).to receive(:new).and_return(fake_client)
      allow(fake_client).to receive(:get_videos).with(["yt_stats_1"]).and_return([
        { "id" => "yt_stats_1", "statistics" => { "viewCount" => "42", "likeCount" => "5", "commentCount" => "1" } }
      ])

      report = described_class.generate_report(target_date, force: true, fetch_youtube_stats: true)
      expect(report.youtube_stats_snapshot.size).to eq(1)
      expect(report.youtube_stats_snapshot.first["views"]).to eq(42)
    end
  end
end
