# frozen_string_literal: true

class PostPublishResult
  class Staged < Data.define(:path, :post)
    def initialize(path:, post:)
      raise ArgumentError, "A staged post requires a nonblank file path" unless path.is_a?(String) && !path.strip.empty?
      string_fields = %w[title slug series status publication_status publication_method creator_url audience audience_recommendation created_at body]
      valid_post = post.is_a?(Hash) && string_fields.all? { |key| post[key].is_a?(String) } &&
        %w[video_id video_url].all? { |key| post[key].nil? || post[key].is_a?(String) } &&
        post["tags"].is_a?(Array) && post["tags"].all? { |tag| tag.is_a?(String) }
      unless valid_post && post["status"] == "staged" && post["publication_status"] == "awaiting_manual_publish" && post["publication_method"] == "manual"
        raise ArgumentError, "A staged post must explicitly await manual publication"
      end

      values = post.slice(*string_fields, "video_id", "video_url", "tags").transform_values do |value|
        value.is_a?(Array) ? value.map { |tag| tag.dup.freeze }.freeze : value&.dup&.freeze
      end
      super(path: path.dup.freeze, post: values.freeze)
    end

    def status = :staged
    def publication_status = :awaiting_manual_publish
  end

  class Failed < Data.define(:error)
    def initialize(error:)
      raise ArgumentError, "A failed hook requires an error message" unless error.is_a?(String) && !error.strip.empty?

      super(error: error.dup.freeze)
    end

    def status = :failed
  end

  class Skipped < Data.define(:reason)
    def initialize(reason:)
      raise ArgumentError, "A skipped hook requires a reason" unless reason.is_a?(String) && !reason.strip.empty?

      super(reason: reason.dup.freeze)
    end

    def status = :skipped
  end
end
