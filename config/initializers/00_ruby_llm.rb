# frozen_string_literal: true

RubyLLM.configure do |config|
  config.openai_api_key = ENV["OPENAI_API_KEY"] || "sk-local"
  # Point to canonical zdots local llama-server on port 11500
  config.openai_api_base = ENV.fetch("OLLAMA_API_BASE", "http://127.0.0.1:11500/v1")
  config.openai_use_system_role = true
end
