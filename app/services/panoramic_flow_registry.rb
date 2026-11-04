# frozen_string_literal: true

class PanoramicFlowRegistry
  FLOW_DIRECTORY = Rails.root.join("config/panoramic_flows")
  DEFAULT_FLOW_ID = "media-publication.v3"

  class UnknownFlow < StandardError; end

  class << self
    def fetch(flow_id)
      definitions.fetch(flow_id.to_s) { raise UnknownFlow, "Unknown Panoramic flow: #{flow_id}" }
    end

    def for_target(target)
      fetch(target.panoramic_flow_id.presence || DEFAULT_FLOW_ID)
    end

    def default
      fetch(DEFAULT_FLOW_ID)
    end

    def refresh!
      @definitions = nil
      definitions
    end

    private

    def definitions
      @definitions ||= Dir.glob(FLOW_DIRECTORY.join("*.yml")).sort.each_with_object({}) do |path, result|
        definition = PanoramicFlowDefinition.load(path: path)
        raise ArgumentError, "Duplicate Panoramic flow ID: #{definition.flow_id}" if result.key?(definition.flow_id)

        result[definition.flow_id] = definition
      end.freeze
    end
  end
end
