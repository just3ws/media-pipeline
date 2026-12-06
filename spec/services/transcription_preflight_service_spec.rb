# frozen_string_literal: true

require "rails_helper"

RSpec.describe TranscriptionPreflightService do
  it "fetches YouTube metadata and falls back deterministically when local LLM is offline" do
    yt_json = JSON.generate({
      "title" => "Alan Watts - Seeing Through the Net",
      "description" => "A talk on perception and non-duality.\nhttps://example.com/sponsor",
      "duration" => 1240.0
    })

    allow(Open3).to receive(:capture3).and_return([yt_json, "", instance_double(Process::Status, success?: true)])
    allow_any_instance_of(described_class).to receive(:query_local_llm).and_return(nil)

    result = described_class.preflight(source_url: "https://www.youtube.com/watch?v=abc123")

    expect(result[:title]).to eq("Alan Watts - Seeing Through the Net")
    expect(result[:description]).to include("non-duality")
    expect(result[:training_guidance]).not_to include("https://example.com/sponsor")
    expect(result[:tags]).to be_an(Array)
    expect(result[:tags]).not_to be_empty
    expect(result[:suggestion_source]).to eq("deterministic_fallback")
  end
end
