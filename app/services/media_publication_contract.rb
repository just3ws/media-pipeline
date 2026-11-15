# frozen_string_literal: true

class MediaPublicationContract
  class Error < StandardError; end

  class Upload < Data.define(:video_id)
    def self.from_response(response)
      raise Error, "YouTube upload response must be an object" unless response.is_a?(Hash)

      new(video_id: response["id"])
    end

    def initialize(video_id:)
      unless video_id.is_a?(String) && video_id.match?(/\A[A-Za-z0-9_-]+\z/)
        raise Error, "YouTube upload response did not include a valid video ID"
      end

      super(video_id: video_id.dup.freeze)
    end
  end

  class Transcript < Data.define(:text, :vtt)
    def initialize(text:, vtt:)
      unless [text, vtt].all? { |value| value.is_a?(String) && !value.strip.empty? }
        raise Error, "ztranscribe transcription is required to succeed before publication: missing transcript text or WebVTT"
      end

      super(text: text.dup.freeze, vtt: vtt.dup.freeze)
    end
  end

  class Metadata < Data.define(:title, :description, :tags)
    def initialize(title:, description:, tags:)
      unless title.is_a?(String) && !title.strip.empty? && title.length <= 100
        raise Error, "Publication title must contain 1 to 100 characters"
      end
      unless description.is_a?(String) && description.length <= 5000 && !description.match?(/[<>]/)
        raise Error, "Publication description must be a string of at most 5000 characters without angle brackets"
      end
      unless tags.is_a?(Array) && tags.length <= 20 && tags.all? { |tag| tag.is_a?(String) }
        raise Error, "Publication tags must contain at most 20 strings"
      end

      super(title: title.dup.freeze, description: description.dup.freeze, tags: tags.map { |tag| tag.dup.freeze }.freeze)
    end

    def youtube_snippet(category_id:, default_audio_language: nil)
      snippet = { title: title, description: description, tags: tags, categoryId: category_id }
      snippet[:defaultAudioLanguage] = default_audio_language if default_audio_language
      snippet
    end
  end
end
