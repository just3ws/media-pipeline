# frozen_string_literal: true

require "rails_helper"

RSpec.describe SentimentInsightClassifierService do
  let(:target) do
    MediaTarget.create!(
      slug: "ramblin-amblin",
      series_name: "Ramblin' & Amblin'",
      playlist_id: "PLNtb969T2-l0"
    )
  end

  describe "Prong 1: Affective Tone Classifier" do
    it "classifies frustrated and agitated speech, triggering mindfulness flag and friction excerpts" do
      transcript = <<~TEXT
        I am so pissed and annoyed with this broken build process.
        It is complete garbage and an absolute waste of time dealing with this nonsense.
        We are stuck fighting these endless failing CI loops and it is driving me crazy.
      TEXT

      result = described_class.analyze(transcript, duration_seconds: 60.0)

      expect(result[:primary_tone]).to eq("frustrated_agitated")
      expect(result.dig(:scores, :frustration)).to be >= 0.35
      expect(result[:mindfulness_flag]).to be true
      expect(result[:mindfulness_reasons]).not_to be_empty
      expect(result[:friction_excerpts]).not_to be_empty
      expect(result[:friction_excerpts].any? { |e| e[:text].include?("pissed and annoyed") }).to be true
    end

    it "flags elevated delivery tempo combined with cognitive friction" do
      transcript = "We are stuck dealing with friction and failing builds in the queue."
      # 12 words in 3.5 seconds = ~205 WPM
      result = described_class.analyze(transcript, duration_seconds: 3.5)

      expect(result[:mindfulness_flag]).to be true
      expect(result[:mindfulness_reasons].any? { |r| r.include?("Elevated delivery tempo") }).to be true
    end

    it "classifies reflective, contemplative delivery without mindfulness flags" do
      transcript = <<~TEXT
        Walking through the woods this morning, observing the subtle balance in the trees.
        It makes me wonder and contemplate the perspective we bring to software systems.
        There is a gentle stillness and nuance when you listen before speaking.
      TEXT

      result = described_class.analyze(transcript, duration_seconds: 60.0)

      expect(result[:primary_tone]).to eq("reflective_grounded")
      expect(result[:mindfulness_flag]).to be false
      expect(result.dig(:scores, :reflective)).to be > 0.20
    end

    it "classifies constructive, energized delivery" do
      transcript = <<~TEXT
        I am so excited and thrilled about the fantastic momentum we have today!
        The pipeline is running clean, crisp, and elegant.
        We solved the deadlock with true flow and delightful progress.
      TEXT

      result = described_class.analyze(transcript, duration_seconds: 60.0)

      expect(result[:primary_tone]).to eq("constructive_optimistic")
      expect(result[:mindfulness_flag]).to be false
      expect(result.dig(:scores, :optimism)).to be > 0.20
    end

    it "falls back to neutral pragmatic on matter-of-fact statements" do
      transcript = "The server started on port 32000. Five files were copied to the directory."
      result = described_class.analyze(transcript, duration_seconds: 30.0)

      expect(result[:primary_tone]).to eq("neutral_pragmatic")
      expect(result[:mindfulness_flag]).to be false
    end
  end

  describe "Prong 2: Pinnable Insight Extractor" do
    it "extracts high-value heuristics and generates formatted YouTube pinned comments" do
      transcript = <<~TEXT
        In legacy systems, the essence of craftsmanship is not zero defects, but how quickly and safely you can recover.
        The core heuristic is that coupling is a spectrum of change frequency across boundaries.
        What really matters is making failure states observable and self-healing.
      TEXT

      result = described_class.analyze(transcript, duration_seconds: 60.0)

      expect(result[:pinnable_candidate]).to be true
      expect(result[:insights]).not_to be_empty

      top_insight = result[:insights].first
      expect(top_insight[:text]).to include("craftsmanship")
      expect(top_insight[:timestamp]).to match(/\d{2}:\d{2}/)

      comment = result[:suggested_pinned_comment]
      expect(comment).to include("Key Takeaway")
      expect(comment).to include("Discussion:")
      expect(result[:social_hooks]).not_to be_empty
    end

    it "matches WebVTT cue timestamps accurately" do
      transcript_text = "The core heuristic is that decoupling enables rapid rollback."
      vtt_content = <<~VTT
        WEBVTT

        00:01:23.450 --> 00:01:28.900
        The core heuristic is that decoupling enables rapid rollback.
      VTT

      result = described_class.analyze(transcript_text, vtt: vtt_content)

      expect(result[:insights].first[:timestamp]).to eq("01:23")
      expect(result[:suggested_pinned_comment]).to include("[01:23]")
    end
  end

  describe "Edge Cases and Safety" do
    it "handles nil or empty transcripts gracefully" do
      empty_res = described_class.analyze(nil)
      expect(empty_res[:primary_tone]).to eq("neutral_pragmatic")
      expect(empty_res[:mindfulness_flag]).to be false
      expect(empty_res[:insights]).to be_empty

      blank_res = described_class.analyze("   \n  ")
      expect(blank_res[:primary_tone]).to eq("neutral_pragmatic")
    end

    it "exposes ClassyClassifierService as an exact alias" do
      expect(ClassyClassifierService).to eq(described_class)
    end

    it "contains zero em dashes across generated output and messages" do
      transcript = "The fundamental principle is recovery speed over prevention. It drives me crazy when tools fail."
      result = described_class.analyze(transcript)

      all_text = result.to_json
      expect(all_text).not_to include("\u2014")
    end
  end

  describe "MediaAsset Model Integration" do
    it "provides convenience helpers and exports sentiment_analysis in sidecar" do
      asset = MediaAsset.create!(
        media_target: target,
        filename: "VID_20261027_100000.mp4",
        status: "pending",
        transcript_text: "I realized the mental model here is that invariants protect your domain boundaries.",
        duration_seconds: 45.0
      )

      analysis = described_class.analyze_asset(asset)
      asset.update!(sidecar_data: { "sentiment_analysis" => analysis.as_json })

      expect(asset.emotional_tone).to be_present
      expect(asset.mindfulness_flag?).to be false
      expect(asset.pinnable_candidate?).to be true
      expect(asset.insight_score).to be > 0.0

      temp_file = Tempfile.new(["sidecar_test", ".yml"])
      begin
        asset.export_sidecar_yaml!(temp_file.path)
        yaml = YAML.safe_load(File.read(temp_file.path))
        expect(yaml["sentiment_analysis"]).not_to be_nil
        expect(yaml["sentiment_analysis"]["pinnable_candidate"]).to be true
      ensure
        temp_file.close
        temp_file.unlink
      end
    end
  end
end
