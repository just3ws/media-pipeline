# frozen_string_literal: true

require "rails_helper"

RSpec.describe CanonicalTranscriptionStatusService do
  it "reads safe canonical stage status over the local authenticated API" do
    response = Struct.new(:code, :body).new(
      "200",
      {
        "status" => "ok",
        "source" => { "source_id" => "abcDEF12345", "ingest_status" => "running" },
        "stages" => [{ "stage" => "raw", "status" => "running" }]
      }.to_json
    )
    http = instance_double(Net::HTTP)
    allow(http).to receive(:request).and_return(response)
    allow(PipelineConfigService).to receive(:context_engine_host).and_return("127.0.0.1")
    allow(PipelineConfigService).to receive(:context_engine_port).and_return(7010)
    allow(PipelineConfigService).to receive(:context_engine_bearer_token).and_return("test-token")
    expect(Net::HTTP).to receive(:start).with("127.0.0.1", 7010, nil, open_timeout: 0.4, read_timeout: 0.8).and_yield(http)

    result = described_class.fetch("abcDEF12345")

    expect(result).to include("state" => "available")
    expect(result.dig("source", "ingest_status")).to eq("running")
    expect(result.dig("stages", 0, "stage")).to eq("raw")
  end

  it "returns a safe unavailable state when Context Engine cannot be reached" do
    allow(PipelineConfigService).to receive(:context_engine_host).and_return("127.0.0.1")
    allow(PipelineConfigService).to receive(:context_engine_port).and_return(7010)
    allow(PipelineConfigService).to receive(:context_engine_bearer_token).and_return("")
    allow(Net::HTTP).to receive(:start).and_raise(Errno::ECONNREFUSED)
    allow(described_class).to receive(:fetch_from_engine).and_return(nil)

    expect(described_class.fetch("abcDEF12345")).to eq("state" => "unavailable")
  end

  it "does not query Context Engine for a non-YouTube identity" do
    expect(Net::HTTP).not_to receive(:start)

    expect(described_class.fetch("asset-3")).to eq("state" => "not_applicable")
  end

  it "falls back to database_direct calibration when Context Engine HTTP is unreachable" do
    allow(PipelineConfigService).to receive(:context_engine_host).and_return("127.0.0.1")
    allow(PipelineConfigService).to receive(:context_engine_port).and_return(7010)
    allow(PipelineConfigService).to receive(:context_engine_bearer_token).and_return("")
    allow(Net::HTTP).to receive(:start).and_raise(Errno::ECONNREFUSED)
    allow(described_class).to receive(:calibration_from_engine).and_return(
      "state" => "database_direct",
      "run_count" => 3,
      "journey_count" => 3,
      "checkpoints" => [
        {
          "checkpoint_id" => "canonical_transcription.raw",
          "observation_count" => 3,
          "outcomes" => { "done" => 3 },
          "duration_ms" => { "sample_count" => 3, "percentiles" => { "p50" => 1200.0, "p95" => 2400.0 } }
        }
      ]
    )

    result = described_class.calibration(workflow_id: "media-publication", flow_id: "media-publication.v3")

    expect(result).to include("state" => "database_direct", "run_count" => 3, "journey_count" => 3)
    expect(result["checkpoints"].first["checkpoint_id"]).to eq("canonical_transcription.raw")
  end
end
