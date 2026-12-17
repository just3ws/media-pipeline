# frozen_string_literal: true

require "rails_helper"

RSpec.describe VideoScreencapAnalysisService do
  it "analyzes six sampled frames when the transcript is too sparse to title the video" do
    source_directory = Dir.mktmpdir("visual-analysis-spec-")
    source_path = File.join(source_directory, "source.mp4")
    File.write(source_path, "video")
    observed_images = []
    extractor = lambda do |video_path:, timestamp_seconds:, output_path:|
      expect(video_path).to eq(source_path)
      expect(timestamp_seconds).to be > 0
      File.write(output_path, "frame")
      observed_images << output_path
    end
    provider = Class.new do
      class << self
        attr_accessor :request

        def enabled?
          true
        end

        def ask(**request)
          self.request = request
          EpisodeCodexProvider::Response.new(
            content: JSON.generate(
              visual_summary: "A winter drive passes ordinary city streets and a raised highway.",
              topic_candidate: "A Winter Drive Through Town",
              description_candidate: "A quiet winter drive moves past snow and city streets.",
              confidence: "medium",
              frame_observations: Array.new(6) { |index| { timestamp_seconds: index + 1, visual_description: "A winter street." } }
            ),
            provider: "codex_cli",
            model: "codex-default"
          )
        end
      end
    end

    result = described_class.analyze(
      video_path: source_path,
      duration_seconds: 60,
      transcript_text: "We are here. It is cold today.",
      source_sha256: "a" * 64,
      provider: provider,
      frame_extractor: extractor
    )

    expect(result).to include("status" => "complete", "analyzed_frame_count" => 6, "source_sha256" => "a" * 64)
    expect(result.fetch("topic_candidate")).to eq("A Winter Drive Through Town")
    expect(provider.request.fetch(:images).length).to eq(6)
    expect(provider.request.fetch(:instructions)).to include("infer identity")
    expect(observed_images).to all(satisfy { |path| !File.exist?(path) })
  ensure
    FileUtils.remove_entry(source_directory) if source_directory && File.directory?(source_directory)
  end

  it "fails closed when the source has no stable content identity" do
    provider = double("Codex provider", enabled?: true)
    expect(provider).not_to receive(:ask)
    result = described_class.analyze(
      video_path: "/does/not/exist.mp4",
      duration_seconds: 30,
      transcript_text: "Only a few words.",
      source_sha256: nil,
      provider: provider
    )

    expect(result).to include("status" => "unavailable", "reason_code" => "source_identity_unavailable")
  end
end
