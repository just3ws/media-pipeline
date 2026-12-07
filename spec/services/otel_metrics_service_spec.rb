# frozen_string_literal: true

require "rails_helper"

RSpec.describe OtelMetricsService do
  describe ".record_quota_spend" do
    it "is a safe no-op in test env without raising" do
      expect {
        described_class.record_quota_spend(units: 50, remaining_units: 9950, operation: "update_video")
      }.not_to raise_error
    end
  end

  describe ".record_av_grade" do
    it "is a safe no-op in test env without raising" do
      expect {
        described_class.record_av_grade(status: "pass", lufs: -14.2)
      }.not_to raise_error
    end
  end

  describe ".record_transcription_rtf" do
    it "handles zero or nil duration safely" do
      expect {
        described_class.record_transcription_rtf(elapsed_seconds: 1.5, audio_duration_seconds: 0)
      }.not_to raise_error
    end
  end

  describe ".emit_log" do
    it "is a safe no-op in test env without raising" do
      expect {
        described_class.emit_log(severity: "INFO", body: "test", attributes: { key: "val" })
      }.not_to raise_error
    end
  end
end
