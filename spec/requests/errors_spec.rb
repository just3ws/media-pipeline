# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Errors UI", type: :request do
  let!(:pipeline_error) do
    PipelineError.create!(
      fingerprint: "fp-test-1",
      exception_class: "Errno::EDEADLK",
      message: "Resource deadlock avoided",
      app_backtrace: ["app/services/google_drive_workspace_service.rb:994"],
      source: "active_job",
      severity: "error",
      handled: false,
      occurrences_count: 3,
      first_seen_at: 1.hour.ago,
      last_seen_at: Time.current,
      panoramic_run_id: "run-abc-123",
      panoramic_stage: "enrichment",
      panoramic_point_id: "enrichment.process",
      last_trace_id: "c" * 32
    )
  end

  it "renders unresolved errors with Jaeger and Panoramic links" do
    get errors_path
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Errno::EDEADLK")
    expect(response.body).to include("3x")
    expect(response.body).to include("/panoramic/run-abc-123")
    expect(response.body).to include("/trace/#{'c' * 32}")
  end

  it "resolves and reopens an error" do
    post resolve_error_path(pipeline_error)
    expect(response).to redirect_to(errors_path)
    expect(pipeline_error.reload).to be_resolved

    post reopen_error_path(pipeline_error)
    expect(response).to redirect_to(errors_path(status: "resolved"))
    expect(pipeline_error.reload).not_to be_resolved
  end
end
