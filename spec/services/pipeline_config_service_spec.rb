# frozen_string_literal: true

require "rails_helper"

RSpec.describe PipelineConfigService do
  describe ".config" do
    it "loads pipeline configuration from config/pipeline_stages.yml" do
      expect(described_class.config).to be_a(Hash)
      expect(described_class.pipeline["name"]).to include("Media Intake")
    end

    it "exposes 10 ordered processing stages including hydration verification" do
      stages = described_class.stages
      expect(stages.size).to eq(10)
      expect(stages.map { |s| s["key"] }).to eq(%w[
        ingress hydration concurrency staging audio_dsp transcription metadata youtube_upload captions_sync archival_release
      ])
    end

    it "exposes 9 ordered swimlane columns that match asset lifecycle states" do
      swimlanes = described_class.swimlanes
      expect(swimlanes.size).to eq(9)
      expect(swimlanes.map { |s| s["key"] }).to eq(%w[
        staged pending hydrating processing enriched publishing processed blocked failed
      ])
    end

    it "provides quota configuration and costs" do
      expect(described_class.daily_budget).to eq(10_000)
      expect(described_class.quota_costs["video_upload"]).to eq(1)
      expect(described_class.daily_video_upload_limit).to eq(100)
      expect(described_class.quota_costs["captions_upload"]).to eq(400)
      expect(described_class.quota_costs["playlist_insert"]).to eq(50)
    end

    it "verifies zero em dashes in pipeline_stages.yml" do
      content = File.read(described_class::CONFIG_PATH)
      expect(content).not_to include("\u2014")
    end

    it "provides configurable storage root and channel directory" do
      expect(described_class.storage["local_root"]).to eq("~/ai/media-pipeline")
      expect(described_class.channel_dir).to eq("just3ws-mike")
      expect(described_class.local_base).to end_with("/just3ws-mike")
    end

    it "provides configurable working directory, companion site root, and state paths" do
      expect(described_class.working_directory).to end_with("media-pipeline")
      expect(described_class.site_root).to end_with("just3ws.github.io")
      expect(described_class.state_dir).to end_with(".local/state/just3ws")
      expect(described_class.sidecars_dir).to end_with("sidecars")
      expect(described_class.corrupt_ledger).to end_with("media_intake_corrupt.ltsv")
      expect(described_class.server_log).to end_with("media_pipeline_server.log")
    end

    it "provides configurable network ports, hosts, and service endpoints" do
      expect(described_class.host).to eq("media-pipeline.localhost")
      expect(described_class.public_url).to eq("https://media-pipeline.localhost")
      expect(described_class.site_host).to eq("www.just3ws.localhost")
      expect(described_class.site_url).to eq("https://www.just3ws.localhost")
      expect(described_class.port).to eq(32_000)
      expect(described_class.llm_port).to eq(11_500)
      expect(described_class.embed_port).to eq(11_501)
      expect(described_class.postgres_port).to eq(5432)
      expect(described_class.otel_port).to eq(4318)
    end

    it "provides configurable dehum forensic audio restoration paths" do
      expect(described_class.dehum_root).to end_with("dehum")
      expect(described_class.dehum_archive_dir).to end_with("ai/dehum")
      expect(described_class.dehum_binaries.first).to end_with("fix_video.sh")
    end

    it "validates NIST SP 800-53 CM configuration constraints and path anchoring" do
      expect(described_class.validate!).to be(true)
      expect(described_class.safe_anchored_path?("/")).to be(false)
      expect(described_class.safe_anchored_path?("/etc")).to be(false)
      expect(described_class.safe_anchored_path?(File.expand_path("~"))).to be(false)
      expect(described_class.safe_anchored_path?(File.expand_path("~/ai/media-pipeline"))).to be(true)

      report = described_class.audit_report
      expect(report[:valid]).to be(true)
      expect(report[:controls]).to include("CM-2", "CM-6", "CM-8")
      expect(report.dig(:effective, :port, :value)).to eq(32_000)
    end

    it "keeps hydrate, enrich, and publish lanes on distinct queues and locks" do
      expect(described_class.lane_queues.uniq.size).to eq(3)
      expect(described_class.hydrate_concurrency_key).not_to eq(described_class.concurrency_key)
      expect(described_class.hydrate_concurrency_key).not_to eq(described_class.publish_concurrency_key)
    end

    it "exposes canonical context_engine_url on loopback port" do
      expect(described_class.context_engine_url).to eq("http://127.0.0.1:7010")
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

  it "recognizes a cloud-backed local alias without enumerating the same root" do
    Dir.mktmpdir do |root|
      cloud = File.join(root, "cloud")
      local = File.join(root, "local")
      channel = File.join(cloud, described_class.channel_dir)
      FileUtils.mkdir_p(channel)
      File.symlink(cloud, local)
      allow(described_class).to receive(:local_root).and_return(local)
      allow(described_class).to receive(:env_val).with("MEDIA_PIPELINE_CLOUD_ROOT").and_return(cloud)
      allow(Dir).to receive(:children).and_call_original

      expect(Dir).not_to receive(:children).with(channel)
      expect(described_class.cloud_base).to eq(channel)
      expect(described_class.unique_intake_roots).to eq([File.join(local, described_class.channel_dir)])
    end
  end
end
