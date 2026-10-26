# frozen_string_literal: true

require "rails_helper"

RSpec.describe PipelineClassifierService do
  describe ".classify_archetype" do
    it "classifies walking field recordings as freeform_field_notes" do
      res = described_class.classify_archetype(
        "Good morning walking on the suburban trail thinking about software craftsmanship.",
        filename: "VID_20261026_090000.mp4"
      )
      expect(res[:decision]).to eq("freeform_field_notes")
      expect(res[:confidence]).to be > 0.5
    end

    it "classifies high-voltage DSP discussions as structured_errata" do
      res = described_class.classify_archetype(
        "In this errata demonstration we inspect the 60hz 345kv clock drift and dehum filter cascade.",
        filename: "errata_dehum.mp4"
      )
      expect(res[:decision]).to eq("structured_errata")
      expect(res[:confidence]).to be > 0.5
    end
  end

  describe ".classify_error_triage" do
    it "classifies quotaExceeded errors as upstream_quota_blocked" do
      res = described_class.classify_error_triage("YouTube API error: quotaExceeded (dailyLimitExceeded)")
      expect(res[:decision]).to eq("upstream_quota_blocked")
      expect(res[:remediation]).to include("02:00 AM CT")
    end

    it "classifies connection timeouts as transient_network_retry" do
      res = described_class.classify_error_triage("Faraday::TimeoutError: connection reset by peer (503 Service Unavailable)")
      expect(res[:decision]).to eq("transient_network_retry")
    end

    it "classifies ffmpeg errors as audio_codec_resample" do
      res = described_class.classify_error_triage("ffmpeg audio extraction failed: invalid audio stream")
      expect(res[:decision]).to eq("audio_codec_resample")
    end
  end
end
