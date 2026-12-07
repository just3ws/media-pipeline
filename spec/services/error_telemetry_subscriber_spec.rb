# frozen_string_literal: true

require "rails_helper"

RSpec.describe ErrorTelemetrySubscriber do
  let(:subscriber) { described_class.new }

  after do
    Thread.current[:panoramic_process_context] = nil
  end

  it "maps active Panoramic View process context onto PipelineError and OTel span" do
    PanoramicTrailService.set_process_context(
      run_id: "run-uuid-1234",
      journey_id: "journey-5678",
      correlation_id: "corr-9999",
      flow_id: "media-publication.v3",
      point_id: "enrichment.process",
      stage: "enrichment",
      last_gate_id: "content_identity",
      last_gate_decision: "exit",
      media_asset_id: nil
    )

    err = RuntimeError.new("FFmpeg failed on audio")
    err.set_backtrace(["#{Rails.root}/app/jobs/enrich_media_asset_job.rb:160:in 'perform'"])

    span_ctx = OpenTelemetry::Trace::SpanContext.new(trace_id: "a" * 16, span_id: "b" * 8)
    fake_span = instance_double(OpenTelemetry::Trace::Span, context: span_ctx)
    allow(OpenTelemetry::Trace).to receive(:current_span).and_return(fake_span)
    expect(fake_span).to receive(:record_exception).with(err).at_least(:once)
    expect(fake_span).to receive(:status=).with(an_instance_of(OpenTelemetry::Trace::Status)).at_least(:once)
    expect(fake_span).to receive(:add_attributes).with(
      hash_including(
        "error" => true,
        "exception.type" => "RuntimeError",
        "pv.run_id" => "run-uuid-1234",
        "pv.journey_id" => "journey-5678",
        "pv.point_id" => "enrichment.process",
        "pv.stage" => "enrichment",
        "pv.last_gate_id" => "content_identity",
        "pv.last_gate_decision" => "exit"
      )
    ).at_least(:once)

    subscriber.report(
      err,
      handled: false,
      severity: :error,
      context: { api_key: "secret-should-scrub", job_id: "job-1" },
      source: "active_job"
    )

    record = PipelineError.last
    expect(record.exception_class).to eq("RuntimeError")
    expect(record.panoramic_run_id).to eq("run-uuid-1234")
    expect(record.panoramic_journey_id).to eq("journey-5678")
    expect(record.panoramic_point_id).to eq("enrichment.process")
    expect(record.panoramic_stage).to eq("enrichment")
    expect(record.panoramic_last_gate_id).to eq("content_identity")
    expect(record.panoramic_last_gate_decision).to eq("exit")
    expect(record.last_trace_id).to eq(span_ctx.hex_trace_id)
    expect(record.last_context).to eq("job_id" => "job-1")
    expect(record.occurrences_count).to eq(1)

    # Repeat occurrence increments counter on same fingerprint
    subscriber.report(err, handled: false, severity: :error, context: {}, source: "active_job")
    expect(record.reload.occurrences_count).to eq(2)
  end
end
