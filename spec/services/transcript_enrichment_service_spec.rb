# frozen_string_literal: true

require "rails_helper"

RSpec.describe TranscriptEnrichmentService do
  let(:sample_transcript) do
    <<~TRANSCRIPT
      Welcome to this technical session exploring legacy software modernization.
      Today we examine how opaque coupling causes pager stress and transactional failures.

      When we stabilize production, our first goal is lowering operational anxiety.
      We establish legible boundaries and measure latency across distributed services.

      Next we refactor the core intake pipeline into independent workers.
      Kent Beck's four rules of simple design guide our domain modeling.

      Finally we ship small, reversible changes that leave code gentler than we found it.
      Thank you for listening to this episode.
    TRANSCRIPT
  end

  describe "#generate_chapters" do
    it "generates valid YouTube chapter markers starting at 00:00" do
      chapters = described_class.generate_chapters(sample_transcript, duration_seconds: 600)

      expect(chapters).to be_an(Array)
      expect(chapters.size).to be >= 3
      expect(chapters.first).to match(/^00:00\s+.+/)

      chapters.each do |ch|
        expect(ch).to match(/^\d{2}:\d{2}\s+.+/)
        expect(ch).not_to include("\u2014")
      end
    end

    it "returns fallback chapters when transcript is blank" do
      chapters = described_class.generate_chapters(nil)
      expect(chapters.size).to eq(3)
      expect(chapters.first).to match(/^00:00/)
    end
  end

  describe "#generate_takeaways" do
    it "extracts practical engineering takeaways" do
      takeaways = described_class.generate_takeaways(sample_transcript)

      expect(takeaways).to be_an(Array)
      expect(takeaways.size).to be_between(1, 3)
      takeaways.each do |t|
        expect(t).not_to include("\u2014")
      end
    end
  end
end
