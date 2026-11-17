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
