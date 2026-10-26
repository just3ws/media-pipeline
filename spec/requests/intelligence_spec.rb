# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Intelligence", type: :request do
  let(:target) do
    MediaTarget.create!(
      slug: "test-series",
      series_name: "Test Series",
      playlist_id: "PLTest123"
    )
  end

  let!(:asset) do
    MediaAsset.create!(
      media_target: target,
      filename: "test_recording.mp4",
      status: "processed",
      title: "Architecture & Legacy Systems",
      video_id: "yt_123456",
      transcript_text: "Refactoring legacy code requires safe characterization tests and Kent Beck simple design."
    )
  end

  let!(:chunk) do
    asset.chunks.create!(
      chunk_index: 0,
      start_seconds: 15.0,
      end_seconds: 45.0,
      content: "Refactoring legacy code requires safe characterization tests and Kent Beck simple design."
    )
  end

  describe "GET /api/search" do
    it "returns matches for lexical and semantic queries" do
      get "/api/search", params: { q: "refactoring legacy" }
      expect(response).to have_http_status(:ok)

      json = JSON.parse(response.body)
      expect(json["query"]).to eq("refactoring legacy")
      expect(json["results"]).not_to be_empty

      first_match = json["results"].first
      expect(first_match["title"]).to eq("Architecture & Legacy Systems")
      expect(first_match["youtube_url"]).to include("yt_123456?t=15s")
    end

    it "handles empty queries gracefully" do
      get "/api/search", params: { q: "" }
      expect(response).to have_http_status(:ok)

      json = JSON.parse(response.body)
      expect(json["results"]).to be_empty
    end
  end

  describe "POST /api/ask" do
    it "invokes MediaIntelligenceService and returns answer and citations" do
      allow(MediaIntelligenceService).to receive(:ask).with("What is required for refactoring?", target_id: nil).and_return({
        answer: "Refactoring legacy code requires safe characterization tests and simple design.",
        citations: [
          {
            title: "Architecture & Legacy Systems",
            start_seconds: 15.0,
            content: "Refactoring legacy code requires safe characterization tests."
          }
        ]
      })

      post "/api/ask", params: { q: "What is required for refactoring?" }
      expect(response).to have_http_status(:ok)

      json = JSON.parse(response.body)
      expect(json["question"]).to eq("What is required for refactoring?")
      expect(json["answer"]).to include("Refactoring legacy code requires safe characterization tests")
      expect(json["citations"]).not_to be_empty
    end

    it "returns unprocessable content for blank question" do
      post "/api/ask", params: { q: "" }
      expect(response).to have_http_status(:unprocessable_content)
    end
  end
end
