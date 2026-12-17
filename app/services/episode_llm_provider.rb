# frozen_string_literal: true

require_relative "episode_agy_provider"
require_relative "episode_codex_provider"
require_relative "pipeline_config_service"

class EpisodeLlmProvider
  class << self
    def ask(**arguments)
      provider.ask(**arguments)
    end

    def provider
      case PipelineConfigService.episode_llm_backend
      when "agy" then EpisodeAgyProvider
      when "codex" then EpisodeCodexProvider
      else nil
      end
    end

    def selected?
      !provider.nil?
    end

    def provider_label
      provider == EpisodeCodexProvider ? "codex_cli" : (provider == EpisodeAgyProvider ? "agy_cli" : "loopback_local")
    end

    def model_label
      provider ? provider.model_label : PipelineConfigService.llm_model
    end
  end
end
