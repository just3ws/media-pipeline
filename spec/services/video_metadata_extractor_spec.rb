# frozen_string_literal: true

require "rails_helper"

RSpec.describe VideoMetadataExtractor do
  describe ".extract" do
    it "returns empty metadata for non-existent files" do
      result = described_class.extract("/tmp/non_existent_video.mp4")
      expect(result[:latitude]).to be_nil
      expect(result[:longitude]).to be_nil
      expect(result[:duration_seconds]).to be_nil
    end
  end

  describe "#parse_location" do
    let(:extractor) { described_class.new("/tmp/test.mp4") }

    it "parses ISO 6709 location coordinates accurately" do
      geo = extractor.send(:parse_location, "+42.2467-088.3170+240.5/")
      expect(geo[:latitude]).to eq(42.2467)
      expect(geo[:longitude]).to eq(-88.317)
      expect(geo[:altitude]).to eq(240.5)
    end

    it "handles nil location string gracefully" do
      geo = extractor.send(:parse_location, nil)
      expect(geo[:latitude]).to be_nil
      expect(geo[:longitude]).to be_nil
      expect(geo[:altitude]).to be_nil
    end
  end
end
