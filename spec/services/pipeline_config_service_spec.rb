# frozen_string_literal: true

require "rails_helper"

RSpec.describe PipelineConfigService do
  describe ".config" do
    it "loads pipeline configuration from config/pipeline_stages.yml" do
      expect(described_class.config).to be_a(Hash)
      expect(described_class.pipeline["name"]).to include("Media Intake")
    end

    it "exposes 9 ordered processing stages" do
      stages = described_class.stages
      expect(stages.size).to eq(9)
      expect(stages.map { |s| s["key"] }).to eq(%w[
        ingress concurrency staging audio_dsp transcription metadata youtube_upload captions_sync archival_release
      ])
    end

    it "exposes 6 ordered swimlane columns" do
      swimlanes = described_class.swimlanes
      expect(swimlanes.size).to eq(6)
      expect(swimlanes.map { |s| s["key"] }).to eq(%w[
        staged pending processing processed blocked failed
      ])
    end

    it "provides quota configuration and costs" do
      expect(described_class.daily_budget).to eq(10_000)
      expect(described_class.quota_costs["video_upload"]).to eq(1600)
      expect(described_class.quota_costs["captions_upload"]).to eq(400)
      expect(described_class.quota_costs["playlist_insert"]).to eq(50)
    end

    it "verifies zero em dashes in pipeline_stages.yml" do
      content = File.read(described_class::CONFIG_PATH)
      expect(content).not_to include("\u2014")
    end

    it "provides configurable storage root and channel directory" do
      expect(described_class.storage["local_root"]).to eq("~/ai/media-pipeline")
      expect(described_class.channel_dir).to eq("whoistechcmty")
      expect(described_class.local_base).to end_with("/whoistechcmty")
    end
  end

  describe ".stage" do
    it "finds a stage by key" do
      stage = described_class.stage("audio_dsp")
      expect(stage).not_to be_nil
      expect(stage["task_name"]).to include("ffmpeg")
      expect(stage["slo"]).to eq("0 NVMe waste")
    end
  end
end
