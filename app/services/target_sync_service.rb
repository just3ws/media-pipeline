# frozen_string_literal: true

require "yaml"
require "open-uri"

class TargetSyncService
  DEFAULT_TARGETS_PATH = PipelineConfigService.targets_config
  TARGET_POLICIES_PATH = File.expand_path("../../config/media_targets", __dir__)
  VALID_PRIVACY_VALUES = %w[public unlisted private].freeze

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
        policy = load_target_policy(slug, required: source.to_s == DEFAULT_TARGETS_PATH.to_s)
        cfg = cfg.merge(policy)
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
          youtube_contains_synthetic_media: cfg.fetch(:youtube_contains_synthetic_media, false),
          panoramic_flow_id: cfg[:panoramic_flow_id] || PanoramicFlowRegistry::DEFAULT_FLOW_ID,
          transcription_prompt: cfg[:transcribe_prompt],
          intro_structure: cfg[:intro_structure],
          outro_structure: cfg[:outro_structure],
          editorial_review_required: cfg.key?(:editorial_review_required) ? cfg[:editorial_review_required] : true
        )
        target.save!
      end
    end
  end

  def self.load_target_policy(slug, required:)
    path = File.join(TARGET_POLICIES_PATH, "#{slug}.yml")
    unless File.file?(path)
      raise ArgumentError, "Missing playlist policy file: #{path}" if required

      return {}
    end

    policy = YAML.safe_load_file(path, permitted_classes: [Symbol], symbolize_names: true) || {}
    raise ArgumentError, "Target policy slug mismatch in #{path}" unless policy[:target_slug].to_s == slug.to_s
    if policy.key?(:default_privacy) && !VALID_PRIVACY_VALUES.include?(policy[:default_privacy].to_s)
      raise ArgumentError, "Invalid default_privacy in #{path}"
    end
    if policy.key?(:editorial_review_required) && ![true, false].include?(policy[:editorial_review_required])
      raise ArgumentError, "editorial_review_required must be boolean in #{path}"
    end
    if policy.key?(:youtube_contains_synthetic_media) && ![true, false].include?(policy[:youtube_contains_synthetic_media])
      raise ArgumentError, "youtube_contains_synthetic_media must be boolean in #{path}"
    end

    policy.except(:target_slug)
  end
  private_class_method :load_target_policy
end
