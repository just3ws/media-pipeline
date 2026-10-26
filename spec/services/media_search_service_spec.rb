# frozen_string_literal: true

require "rails_helper"

RSpec.describe MediaSearchService do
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
      filename: "test_rec.mp4",
      status: "processed",
      title: "Clean Code & Testing",
      video_id: "yt_123"
    )
  end

  let!(:chunk) do
    asset.chunks.create!(
      chunk_index: 0,
      start_seconds: 10.0,
      end_seconds: 30.0,
      content: "Software Craftsmanship McHenry County focuses on disciplined testing and clean architecture."
    )
  end

  describe ".search" do
    it "finds matching chunks via lexical search when vector embedding is unavailable" do
      allow(EmbeddingService).to receive(:embed).and_return(nil)

      results = described_class.search("disciplined testing")
      expect(results).not_to be_empty
      first = results.first
      expect(first[:title]).to eq("Clean Code & Testing")
      expect(first[:matches]).to include(:lexical)
      expect(first[:youtube_url]).to eq("https://youtu.be/yt_123?t=10s")
    end

    it "combines lexical and vector scores via Reciprocal Rank Fusion" do
      fake_vector = Array.new(768, 0.05)
      chunk.update_columns(embedding: fake_vector)
      allow(EmbeddingService).to receive(:embed).and_return(fake_vector)

      results = described_class.search("Software Craftsmanship McHenry County")
      expect(results).not_to be_empty
      first = results.first
      expect(first[:matches]).to include(:lexical)
      expect(first[:matches]).to include(:vector)
      expect(first[:score]).to be > 0.02
    end
  end
end
