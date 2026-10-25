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

  def self.load_config
    if File.exist?(CONFIG_PATH)
      YAML.load_file(CONFIG_PATH) || {}
    else
      {}
    end
  end
end
