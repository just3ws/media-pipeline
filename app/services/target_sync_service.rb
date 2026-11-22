# frozen_string_literal: true

require "yaml"
require "open-uri"

class TargetSyncService
  DEFAULT_TARGETS_PATH = PipelineConfigService.targets_config

  def self.sync(source = DEFAULT_TARGETS_PATH)
    raw = if source.start_with?("http://", "https://")
            URI.open(source).read
    elsif File.exist?(source)
            File.read(source)
    else
            raise ArgumentError, "Cannot resolve target configuration source: #{source}"
    end

    data = YAML.safe_load(raw, permitted_classes: [Symbol], symbolize_names: true)
    channels = data[:channels] || {}

    channels.each_value do |channel_info|
      targets = channel_info[:targets] || {}
      targets.each do |slug, cfg|
        target = MediaTarget.find_or_initialize_by(slug: slug.to_s)
        target.assign_attributes(
          channel_handle: channel_info[:channel_handle] || "@just3ws-mike",
          playlist_id: cfg[:playlist_id],
          series_name: cfg[:series_name],
          archetype: cfg[:archetype],
          category_id: cfg[:category_id] || "28",
          default_audio_language: cfg[:default_audio_language],
          default_privacy: cfg[:default_privacy] || "unlisted",
          ephemerality_enabled: cfg.dig(:ephemerality, :enabled) || false,
          vault_playlist_id: cfg.dig(:ephemerality, :vault_playlist_id),
          tags: cfg[:tags] || [],
          description_template: cfg[:description_template],
          publication_context: cfg[:publication_context] || cfg[:purpose],
          test_only: cfg[:test_only] || false,
          panoramic_flow_id: cfg[:panoramic_flow_id] || PanoramicFlowRegistry::DEFAULT_FLOW_ID,
          transcription_prompt: cfg[:transcribe_prompt],
          intro_structure: cfg[:intro_structure],
          outro_structure: cfg[:outro_structure]
        )
        target.save!
      end
    end
  end
end
