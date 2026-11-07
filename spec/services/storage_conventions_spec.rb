# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Media Pipeline Storage Conventions" do
  let(:expected_series) do
    %w[the-sound-above errata ramblin-amblin phalanx-duel marginalia studio-workbench]
  end

  let(:required_queues) do
    PipelineConfigService::REQUIRED_QUEUES
  end

  describe "canonical hierarchy invariants" do
    it "anchors channel root strictly to whoistechcmty" do
      expect(PipelineConfigService.channel_dir).to eq("whoistechcmty")
    end

    it "configures local root baseline to ~/ai/media-pipeline" do
      expect(PipelineConfigService.storage["local_root"]).to eq("~/ai/media-pipeline")
    end

    it "anchors cloud root pattern to My Drive/ai/media-pipeline" do
      expect(PipelineConfigService.cloud_root_pattern).to include("ai/media-pipeline")
      patterns = PipelineConfigService.cloud_root_patterns
      expect(patterns.any? { |p| p.include?("ai/media-pipeline") }).to be(true)
    end

    it "validates configuration rules including storage conventions" do
      expect(PipelineConfigService.validate!).to be(true)
    end
  end

  describe "physical directory contracts on host" do
    let(:host_local_base) { File.expand_path("~/ai/media-pipeline/whoistechcmty") }

    it "verifies all target series directories exist under local host storage" do
      # On operator host, verify all target series folders exist
      if Dir.exist?(host_local_base)
        expected_series.each do |series|
          target_dir = File.join(host_local_base, series)
          expect(Dir.exist?(target_dir)).to be(true), "Expected local directory to exist: #{target_dir}"
        end
      end
    end

    it "verifies staged and pending lifecycle queues exist for every series under local host storage" do
      if Dir.exist?(host_local_base)
        expected_series.each do |series|
          %w[staged pending].each do |queue|
            queue_dir = File.join(host_local_base, series, queue)
            expect(Dir.exist?(queue_dir)).to be(true), "Expected queue directory to exist: #{queue_dir}"
          end
        end
      end
    end

    it "generates a valid storage conventions diagnostic report for configured targets" do
      # Populate mock structure in test tmpdir so report is valid in isolated test runs
      local_base = PipelineConfigService.local_base
      expected_series.each do |series|
        %w[staged pending].each do |queue|
          FileUtils.mkdir_p(File.join(local_base, series, queue))
        end
      end

      report = PipelineConfigService.storage_conventions_report
      expect(report[:valid]).to be(true)
      expect(report[:channel_dir]).to eq("whoistechcmty")
      expect(report[:targets]).to include(*expected_series)
      expect(report[:queues]).to eq(required_queues)
    end
  end
end
