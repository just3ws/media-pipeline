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

    it "classifies interrupted TLS reads as transient_network_retry" do
      res = described_class.classify_error_triage("OpenSSL::SSL::SSLError: SSL_read: (null) (tls_retry_write_records failure)")
      expect(res[:decision]).to eq("transient_network_retry")
    end

    it "classifies ffmpeg errors as audio_codec_resample" do
      res = described_class.classify_error_triage("ffmpeg audio extraction failed: invalid audio stream")
      expect(res[:decision]).to eq("audio_codec_resample")
    end

    it "classifies source read deadlocks with a specific recovery and no false confidence percentage" do
      res = described_class.classify_error_triage("Resource deadlock avoided - read")

      expect(res[:decision]).to eq("local_source_read_recovery")
      expect(res[:matched_rules]).to eq(["local_source_read_recovery"])
      expect(res[:rationale]).to include("Matched diagnostic rule")
      expect(res[:remediation]).to include("local lane staging")
      expect(res).not_to have_key(:confidence)
    end

    it "uses application frames beyond the leading library frames when triaging" do
      backtrace = Array.new(10) { "/gems/net-http/request.rb:1:in `request'" }
      backtrace << "/repo/app/jobs/publish_media_asset_job.rb:42: no such file or directory"

      res = described_class.classify_error_triage("unexpected read failure", backtrace: backtrace)

      expect(res[:decision]).to eq("quarantine_operator_review")
      expect(res[:matched_rules]).to eq(["quarantine_operator_review"])
      expect(res[:rationale]).to include("Matched diagnostic rule")
    end

    it "classifies editorial review holds as editorial_review_hold" do
      res = described_class.classify_error_triage("Editorial review required: confirm recording quality, consent, rights, sensitive content, and metadata.")
      expect(res[:decision]).to eq("editorial_review_hold")
      expect(res[:matched_rules]).to eq(["editorial_review_hold"])
      expect(res[:remediation]).to include("editorial review")
    end

    it "explains when operator review is only the no-match fallback" do
      res = described_class.classify_error_triage("unrecognized failure")

      expect(res[:decision]).to eq("quarantine_operator_review")
      expect(res[:matched_rules]).to be_empty
      expect(res[:rationale]).to include("No known diagnostic rule matched")
    end
  end
end
