# frozen_string_literal: true

require "rails_helper"

RSpec.describe SoundAboveCurriculumService do
  describe ".episodes" do
    it "loads the 35 canonical episodes from data/sound_above_sequence.json" do
      episodes = described_class.episodes
      expect(episodes).to be_an(Array)
      expect(episodes.size).to eq(35)
    end
  end

  describe ".find_episode" do
    it "finds Episode 1 by number" do
      ep = described_class.find_episode(1)
      expect(ep).not_to be_nil
      expect(ep["interviewee"]).to eq("Sergio Pereira")
    end
  end

  describe ".teleprompter_acts_for" do
    it "returns 6 structured acts with director cues for Episode 1" do
      acts = described_class.teleprompter_acts_for(1)
      expect(acts.size).to eq(6)
      expect(acts[0][:title]).to eq("Cold Open & Personal Grounding")
      expect(acts[0][:prompt]).to include("Sergio Pereira")
      expect(acts[1][:title]).to eq("Setting the Historical Scene")
    end

    it "contains zero em dashes across acts" do
      acts = described_class.teleprompter_acts_for(1)
      acts.each do |act|
        expect(act[:prompt]).not_to include("\u2014")
        expect(act[:prompt]).not_to match(/\s--\s/)
      end
    end

    it "directs support to the owner's current Patreon account" do
      outro = described_class.teleprompter_acts_for(1).last[:prompt]

      expect(outro).to include("patreon.com/just3ws")
      expect(outro).not_to include("patreon.com/whoistechcmty")
    end
  end
end
