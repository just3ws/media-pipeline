# frozen_string_literal: true

class EmbeddingService
  LOCAL_EMBED_ENDPOINT = "http://127.0.0.1:11501/v1"
  EMBED_MODEL = "nomic-embed"

  class << self
    def embed(text)
      sanitized = text.to_s.strip
      return nil if sanitized.blank?

      ctx = context
      res = RubyLLM.embed(
        sanitized,
        provider: :openai,
        model: EMBED_MODEL,
        assume_model_exists: true,
        context: ctx
      )
      res.vectors
    rescue StandardError => e
      Rails.logger.error("[EmbeddingService] Failed to generate embedding: #{e.message}")
      nil
    end

    private

    def context
      @context ||= begin
        cfg = RubyLLM.config.dup
        cfg.openai_api_base = LOCAL_EMBED_ENDPOINT
        RubyLLM::Context.new(cfg)
      end
    end
  end
end
