# frozen_string_literal: true

require "rails_helper"

RSpec.describe TranscriptChunkerService do
  let(:vtt_sample) do
    <<~VTT
      WEBVTT

      00:00:01.000 --> 00:00:05.500
      Welcome back to Software Craftsmanship McHenry County.

      00:00:05.500 --> 00:00:10.000
      Today we are discussing simple design and Kent Beck principles.

      00:00:10.000 --> 00:00:15.000
      Characterization testing allows safe refactoring without altering contracts.
    VTT
  end

  describe ".chunk_vtt" do
    it "parses cues and produces timestamped chunks" do
      chunks = described_class.chunk_vtt(vtt_sample)
      expect(chunks).not_to be_empty

      first = chunks.first
      expect(first[:chunk_index]).to eq(0)
      expect(first[:start_seconds]).to eq(1.0)
      expect(first[:end_seconds]).to eq(15.0)
      expect(first[:content]).to include("Software Craftsmanship McHenry County")
      expect(first[:content]).to include("Kent Beck")
    end
  end

  describe ".chunk_plain_text" do
    it "splits plain text into overlapping word slices" do
      text = 100.times.map { |i| "word#{i}" }.join(" ")
      chunks = described_class.chunk_plain_text(text)
      expect(chunks).not_to be_empty
      expect(chunks.first[:start_seconds]).to be_nil
      expect(chunks.first[:content]).to include("word0")
    end
  end
end
