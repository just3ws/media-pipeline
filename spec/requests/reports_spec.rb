# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Reports", type: :request do
  let(:test_reports_dir) { Rails.root.join("tmp/test_reports_requests") }

  before do
    FileUtils.rm_rf(test_reports_dir)
    allow(PipelineConfigService).to receive(:daily_reports_dir).and_return(test_reports_dir.to_s)
  end

  after do
    FileUtils.rm_rf(test_reports_dir)
  end

  it "shows per-asset blockage reasons, event triggers, and remediation in the daily report" do
    report = DailyActivityReport.create!(
      report_date: Date.new(2026, 11, 20), report_kind: "on_demand", trigger: "on_demand",
      window_started_at: 1.hour.ago, window_ended_at: Time.current, status: "attention_needed",
      summary_markdown: "Blockage review", details: {
        "blockage_analysis" => {
          "self_resolves_count" => 1, "operator_action_count" => 1,
          "items" => [{
            "asset_id" => 123, "status" => "blocked", "reason_code" => "title_review",
            "reason" => "The title needs operator review.", "self_resolves" => false,
            "remediation_steps" => ["Review the title candidate."], "cockpit_path" => "/media_assets/123"
          }, {
            "asset_id" => 124, "status" => "enriched", "reason_code" => "quota_wait",
            "reason" => "Quota cooldown is delaying publication.", "self_resolves" => true,
            "resolves_when" => "Quota resets and dispatch resumes.", "cockpit_path" => "/media_assets/124"
          }]
        }
      }
    )

    get report_path(report)

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Why assets are waiting", "#123", "Review the title candidate.", "Quota resets and dispatch resumes.")
  end

  it "renders index, show, generate, compare, and API compare endpoints" do
    r1 = DailyActivityReportService.generate_report(Date.new(2026, 11, 14), trigger: "backfill")
    r2 = DailyActivityReportService.generate_report(Date.new(2026, 11, 15), trigger: "backfill")

    get reports_path
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Report Catalog")

    get report_path(r2)
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Per-Video Stage Timings")

    get compare_reports_path, params: { ids: [r1.id, r2.id] }
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Comparative Period Analytics")

    get exceptions_reports_path(report_id: r2.id)
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Exceptions, Recurring Errors")

    get "/api/reports/compare", params: { ids: "#{r1.id},#{r2.id}" }
    expect(response).to have_http_status(:ok)
    json = JSON.parse(response.body)
    expect(json["reports"].size).to eq(2)
    expect(json["kpi_deltas"]).to be_an(Array)

    expect do
      post generate_reports_path, params: { preset: "last_24h", series_slug: "ramblin-amblin" }
    end.to change(DailyActivityReport.on_demand, :count).by(1)
    expect(response).to have_http_status(:redirect)

    on_demand = DailyActivityReport.on_demand.last
    get report_path(on_demand, format: :csv)
    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq("text/csv")

    get report_path(on_demand, format: :text)
    expect(response).to have_http_status(:ok)

    expect do
      delete report_path(on_demand)
    end.to change(DailyActivityReport, :count).by(-1)

    expect do
      delete report_path(r1)
    end.not_to change(DailyActivityReport, :count)
  end
end
