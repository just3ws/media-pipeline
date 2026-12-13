# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Backlog board", type: :request do
  it "renders the Backlog.md board with MP tasks and JSON format" do
    get backlog_path
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Pipeline Backlog (Backlog.md)")
    expect(response.body).to include("MP-010")

    get backlog_path(format: :json)
    expect(response).to have_http_status(:ok)
    json = JSON.parse(response.body)
    expect(json["total"]).to be >= 1
    expect(json["columns"].keys).to include("In Progress", "To Do", "Done")
  end

  it "filters tasks by label" do
    get backlog_path(label: "ui")
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("MP-010")
  end
end
