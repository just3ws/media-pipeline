# frozen_string_literal: true

require "rails_helper"

RSpec.describe ReportComparisonService do
  describe ".compare" do
    let!(:report_a) do
      DailyActivityReport.create!(
        report_date: Date.new(2026, 11, 15),
        report_kind: "daily",
        trigger: "scheduled",
        window_started_at: Time.zone.parse("2026-11-14 06:00:00 CST"),
        window_ended_at: Time.zone.parse("2026-11-15 06:00:00 CST"),
        status: "attention_needed",
        published_count: 1,
        failed_count: 2,
        blocked_count: 10,
        quota_spent_units: 2000,
        summary_markdown: "# Day A",
        details: {
          "published_assets" => [{ "id" => 1, "title" => "Ep 1" }],
          "failures" => [{ "error_message" => "Timeout" }],
          "overnight_lifecycle_counts" => { "hydrated" => 2, "transcribed" => 2, "enriched" => 1, "uploaded" => 1 },
          "video_timings" => [
            { "total_duration_ms" => 120_000.0, "total_queue_wait_ms" => 5000.0, "stages" => { "hydration" => { "duration_ms" => 40_000.0 } } }
          ],
          "series_summaries" => {
            "ramblin-amblin" => { "series_name" => "Ramblin' & Amblin'", "published_in_window" => 1, "blocked_count" => 10 }
          },
          "quota_activity" => { "operations_breakdown" => { "upload_video" => 1600 } },
          "patreon_summary" => { "staged_in_window_count" => 1 },
          "ephemerality_summary" => { "retired_in_window" => [] },
          "youtube_stats_snapshot" => [{ "asset_id" => 1, "title" => "Ep 1", "video_id" => "v1", "views" => 10, "likes" => 1, "comments" => 0 }]
        }
      )
    end

    let!(:report_b) do
      DailyActivityReport.create!(
        report_date: Date.new(2026, 11, 16),
        report_kind: "daily",
        trigger: "scheduled",
        window_started_at: Time.zone.parse("2026-11-15 06:00:00 CST"),
        window_ended_at: Time.zone.parse("2026-11-16 06:00:00 CST"),
        status: "nominal",
        published_count: 3,
        failed_count: 0,
        blocked_count: 8,
        quota_spent_units: 3000,
        summary_markdown: "# Day B",
        details: {
          "published_assets" => [{ "id" => 1, "title" => "Ep 1" }, { "id" => 2, "title" => "Ep 2" }, { "id" => 3, "title" => "Ep 3" }],
          "failures" => [],
          "overnight_lifecycle_counts" => { "hydrated" => 4, "transcribed" => 4, "enriched" => 3, "uploaded" => 3 },
          "video_timings" => [
            { "total_duration_ms" => 90_000.0, "total_queue_wait_ms" => 2000.0, "stages" => { "hydration" => { "duration_ms" => 25_000.0 } } }
          ],
          "series_summaries" => {
            "ramblin-amblin" => { "series_name" => "Ramblin' & Amblin'", "published_in_window" => 3, "blocked_count" => 8 }
          },
          "quota_activity" => { "operations_breakdown" => { "upload_video" => 3000 } },
          "patreon_summary" => { "staged_in_window_count" => 2 },
          "ephemerality_summary" => { "retired_in_window" => [{ "asset_id" => 99 }] },
          "youtube_stats_snapshot" => [{ "asset_id" => 1, "title" => "Ep 1", "video_id" => "v1", "views" => 25, "likes" => 4, "comments" => 1 }]
        }
      )
    end

    it "computes KPI deltas, stage diffs, series diffs, and comparative insights" do
      result = described_class.compare([report_a.id, report_b.id])

      pub_row = result["kpi_deltas"].find { |r| r["key"] == "published_count" }
      expect(pub_row["baseline_value"]).to eq(1)
      expect(pub_row["latest_value"]).to eq(3)
      expect(pub_row["delta"]).to eq(2)
      expect(pub_row["pct_change"]).to eq(200.0)
      expect(pub_row["assessment"]).to eq("improved")

      fail_row = result["kpi_deltas"].find { |r| r["key"] == "failed_count" }
      expect(fail_row["delta"]).to eq(-2)
      expect(fail_row["assessment"]).to eq("improved")

      hyd_stage = result["stage_latency_diff"].find { |s| s["stage"] == "hydration" }
      expect(hyd_stage["delta_ms"]).to eq(-15_000.0)

      expect(result["set_diffs"]["published_only_in_latest"]).to contain_exactly("2: Ep 2", "3: Ep 3")
      expect(result["set_diffs"]["resolved_failure_signatures"]).to contain_exactly("Timeout")
      expect(result["insights"]).to include(a_string_including("Production deliveries increased by 2"))
      expect(result["insights"]).to include(a_string_including("Reliability improved"))
      expect(result["youtube_stats_diff"].first["views_delta"]).to eq(15)
    end

    it "raises ArgumentError when fewer than 2 reports are provided" do
      expect { described_class.compare([report_a.id]) }.to raise_error(ArgumentError)
    end
  end
end
