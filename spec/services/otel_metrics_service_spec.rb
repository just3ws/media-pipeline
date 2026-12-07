# frozen_string_literal: true

require "rails_helper"

RSpec.describe OtelMetricsService do
  describe "in test env" do
    it "safely no-ops without raising" do
      expect {
        described_class.record_quota_spend(units: 50, remaining_units: 9950, operation: "update_video")
        described_class.record_av_grade(status: "pass", lufs: -14.2)
        described_class.record_transcription_rtf(elapsed_seconds: 1.5, audio_duration_seconds: 0)
        described_class.emit_log(severity: "INFO", body: "test", attributes: { key: "val" })
      }.not_to raise_error
    end
  end

  describe "when enabled" do
    before do
      allow(described_class).to receive(:enabled?).and_return(true)
    end

    it "emits quota counter and gauge via OpenTelemetry.meter_provider" do
      counter = double("counter")
      gauge = double("gauge")
      meter = double("meter")
      allow(described_class).to receive(:meter).and_return(meter)
      allow(meter).to receive(:create_counter).and_return(counter)
      allow(meter).to receive(:create_gauge).and_return(gauge)

      expect(counter).to receive(:add).with(50, attributes: { "operation" => "update_video" })
      expect(gauge).to receive(:record).with(9950)

      described_class.record_quota_spend(units: 50, remaining_units: 9950, operation: "update_video")
    end

    it "emits trace-correlated logs via OpenTelemetry.logger_provider" do
      logger = double("logger")
      allow(described_class).to receive(:otel_logger).and_return(logger)
      expect(logger).to receive(:on_emit).with(
        severity_text: "ERROR",
        body: "boom",
        attributes: { "pv.run_id" => "run-1" }
      )

      described_class.emit_log(severity: :error, body: "boom", attributes: { pv_run_id: nil, "pv.run_id" => "run-1" }.compact)
    end
  end
end
