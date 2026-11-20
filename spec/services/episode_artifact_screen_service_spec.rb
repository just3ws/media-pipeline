# frozen_string_literal: true

require "tmpdir"
require_relative "../../app/services/episode_artifact_screen_service"

RSpec.describe EpisodeArtifactScreenService do
  around do |example|
    Dir.mktmpdir("episode-artifact-screen") do |directory|
      @scanner_path = File.join(directory, "audit_public_surface.rb")
      File.write(@scanner_path, "# synthetic scanner path\n")
      example.run
    end
  end

  it "returns only validated finding codes from the local scanner" do
    scanner_json = JSON.generate(
      status: "review_required",
      findings: [{ detector: "credential-assignment", category: "credential", risk: "critical", confidence: "high" }]
    )
    process = instance_double(Process::Status, exitstatus: 2)
    expect(Open3).to receive(:capture3).with(RbConfig.ruby, File.realpath(@scanner_path), "--artifact-stdin", stdin_data: "password: SYNTHETIC_MARKER", binmode: true)
      .and_return([scanner_json, "SYNTHETIC_MARKER", process])

    result = described_class.screen("password: SYNTHETIC_MARKER", scanner_path: @scanner_path)

    expect(result.status).to eq("review_required")
    expect(result.findings).to eq([{ "detector" => "credential-assignment", "category" => "credential", "risk" => "critical" }])
    expect(result.privacy_clearance?).to be(false)
  end

  it "does not treat a no-match scan as privacy clearance" do
    process = instance_double(Process::Status, exitstatus: 0)
    allow(Open3).to receive(:capture3).and_return([JSON.generate(status: "no_patterns_detected", findings: []), "", process])

    result = described_class.screen("Synthetic public text", scanner_path: @scanner_path)

    expect(result.status).to eq("no_patterns_detected")
    expect(result.privacy_clearance?).to be(false)
  end

  it "fails closed when scanner configuration is missing or invalid" do
    expect(described_class.screen("text", scanner_path: nil).error_code).to eq("scanner_unavailable")
    expect(described_class.screen("text", scanner_path: "/tmp/not-the-auditor").error_code).to eq("scanner_unavailable")
  end

  it "rejects oversized input without invoking the scanner" do
    expect(Open3).not_to receive(:capture3)

    result = described_class.screen("x" * (described_class::MAX_INPUT_BYTES + 1), scanner_path: @scanner_path)

    expect(result.error_code).to eq("input_too_large")
  end

  it "replaces malformed scanner output with a safe failure code" do
    process = instance_double(Process::Status, exitstatus: 0)
    allow(Open3).to receive(:capture3).and_return(["SYNTHETIC_PRIVATE_MARKER", "", process])

    result = described_class.screen("Synthetic public text", scanner_path: @scanner_path)

    expect(result.error_code).to eq("scanner_failed")
    expect(result.error_code).not_to include("SYNTHETIC_PRIVATE_MARKER")
  end
end
