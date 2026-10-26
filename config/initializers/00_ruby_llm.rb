# frozen_string_literal: true

require_relative "../../app/services/pipeline_config_service"

RubyLLM.configure do |config|
  config.openai_api_key = ENV["OPENAI_API_KEY"] || "sk-local"
  config.openai_api_base = PipelineConfigService.llm_endpoint
  config.openai_use_system_role = true
end
