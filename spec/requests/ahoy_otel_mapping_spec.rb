# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Ahoy <-> OTel bidirectional mapping", type: :request do
  it "stamps OTel trace_id/span_id onto Ahoy::Visit and Ahoy::Event and maps /ahoy filters" do
    span_ctx = OpenTelemetry::Trace::SpanContext.new(trace_id: "d" * 16, span_id: "e" * 8)
    fake_span = instance_double(OpenTelemetry::Trace::Span, context: span_ctx)
    allow(fake_span).to receive(:add_attributes)
    allow(OpenTelemetry::Trace).to receive(:current_span).and_return(fake_span)

    expect(fake_span).to receive(:add_attributes).with(
      hash_including("ahoy.visit_token" => kind_of(String), "ahoy.visitor_token" => kind_of(String))
    ).at_least(:once)

    allow(Ahoy).to receive(:track_bots).and_return(true)
    get root_path, headers: { "User-Agent" => "Mozilla/5.0 (Macintosh; Intel Mac OS X)" }
    expect(response).to have_http_status(:ok)

    visit = Ahoy::Visit.order(:id).last
    event = Ahoy::Event.order(:id).last
    expect(visit.trace_id).to eq(span_ctx.hex_trace_id)
    expect(visit.span_id).to eq(span_ctx.hex_span_id)
    expect(event.trace_id).to eq(span_ctx.hex_trace_id)
    expect(event.properties["trace_id"]).to eq(span_ctx.hex_trace_id)

    get ahoy_dashboard_path(trace_id: span_ctx.hex_trace_id)
    expect(response).to have_http_status(:ok)
    expect(response.body).to include(visit.visit_token.first(8))
    expect(response.body).to include("/trace/#{span_ctx.hex_trace_id}")

    get ahoy_dashboard_path(visit_token: visit.visit_token)
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("visit_token=#{visit.visit_token}")
  end
end
