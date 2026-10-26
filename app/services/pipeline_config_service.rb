# frozen_string_literal: true

require "yaml"

class PipelineConfigService
  CONFIG_PATH = Rails.root.join("config/pipeline_stages.yml")

  def self.config
    @config ||= load_config
  end

  def self.reload!
    @config = load_config
  end

  def self.pipeline
    config["pipeline"] || {}
  end

  def self.stages
    config["stages"] || []
  end

  def self.stage(key)
    stages.find { |s| s["key"] == key.to_s }
  end

  def self.swimlanes
    config["swimlanes"] || []
  end

  def self.quota
    config["quota"] || {}
  end

  def self.quota_costs
    quota["costs"] || { "video_upload" => 1600, "captions_upload" => 400, "playlist_insert" => 50 }
  end

  def self.daily_budget
    quota["daily_budget"] || 10_000
  end

  def self.concurrency_limit
    pipeline["concurrency_limit"] || 1
  end

  def self.safety_floor_gb
    pipeline["safety_floor_gb"] || 10.0
  end

  def self.storage
    config["storage"] || {}
  end

  def self.channel_dir
    storage["channel_dir"] || "whoistechcmty"
  end

  def self.local_root
    return File.expand_path(ENV["MEDIA_PIPELINE_ROOT"]) if ENV["MEDIA_PIPELINE_ROOT"].present?
    return Rails.root.join("tmp/test_media_pipeline").to_s if Rails.env.test?

    File.expand_path(storage["local_root"] || "~/ai/media-pipeline")
  end

  def self.local_base
    File.join(local_root, channel_dir)
  end

  def self.cloud_root_pattern
    return ENV["MEDIA_PIPELINE_CLOUD_ROOT"] if ENV["MEDIA_PIPELINE_CLOUD_ROOT"].present?

    File.expand_path(storage["cloud_root_pattern"] || "~/Library/CloudStorage/GoogleDrive-*/My Drive/media-pipeline")
  end

  def self.cloud_base
    return nil if Rails.env.test? && ENV["MEDIA_PIPELINE_CLOUD_ROOT"].blank?

    match = Dir.glob(File.join(cloud_root_pattern, channel_dir)).first
    return nil unless match && Dir.exist?(match)

    Dir.children(match)
    match
  rescue Errno::EPERM, Errno::EACCES, Errno::ENOENT
    nil
  end

  def self.intake_roots
    [local_base, cloud_base].compact.uniq
  end

  def self.load_config
    if File.exist?(CONFIG_PATH)
      YAML.load_file(CONFIG_PATH) || {}
    else
      {}
    end
  end
end
