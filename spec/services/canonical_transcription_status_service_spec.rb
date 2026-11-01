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
    allow(ENV).to receive(:fetch).and_call_original
    allow(ENV).to receive(:fetch).with("CONTEXT_ENGINE_HOST", "127.0.0.1").and_return("127.0.0.1")
    allow(ENV).to receive(:fetch).with("CONTEXT_ENGINE_PORT", "7010").and_return("7010")
    allow(ENV).to receive(:fetch).with("CONTEXT_ENGINE_BEARER_TOKEN", "").and_return("test-token")
    expect(Net::HTTP).to receive(:start).with("127.0.0.1", 7010, nil, open_timeout: 0.4, read_timeout: 0.8).and_yield(http)

    result = described_class.fetch("abcDEF12345")

    expect(result).to include("state" => "available")
    expect(result.dig("source", "ingest_status")).to eq("running")
    expect(result.dig("stages", 0, "stage")).to eq("raw")
  end

  it "returns a safe unavailable state when Context Engine cannot be reached" do
    allow(ENV).to receive(:fetch).and_call_original
    allow(ENV).to receive(:fetch).with("CONTEXT_ENGINE_HOST", "127.0.0.1").and_return("127.0.0.1")
    allow(ENV).to receive(:fetch).with("CONTEXT_ENGINE_PORT", "7010").and_return("7010")
    allow(ENV).to receive(:fetch).with("CONTEXT_ENGINE_BEARER_TOKEN", "").and_return("")
    allow(Net::HTTP).to receive(:start).and_raise(Errno::ECONNREFUSED)

    expect(described_class.fetch("abcDEF12345")).to eq("state" => "unavailable")
  end

  it "does not query Context Engine for a non-YouTube identity" do
    expect(Net::HTTP).not_to receive(:start)

    expect(described_class.fetch("asset-3")).to eq("state" => "not_applicable")
  end
end
