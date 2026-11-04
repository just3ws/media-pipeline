# frozen_string_literal: true

module Types
  class MediaTargetType < Types::BaseObject
    description "A target publication destination such as a YouTube series playlist"

    field :id, ID, null: false
    field :slug, String, null: false
    field :series_name, String, null: false
    field :playlist_id, String, null: false
    field :archetype, String, null: true
    field :category_id, String, null: true
    field :default_audio_language, String, null: true, description: "Default spoken-language metadata sent with YouTube videos"
    field :default_privacy, String, null: true
    field :ephemerality_enabled, Boolean, null: true
    field :vault_playlist_id, String, null: true
    field :tags, [String], null: true
    field :created_at, GraphQL::Types::ISO8601DateTime, null: false
    field :updated_at, GraphQL::Types::ISO8601DateTime, null: false

    field :asset_count, Integer, null: false
    field :media_assets, [Types::MediaAssetType], null: false

    def asset_count
      object.media_assets.count
    end
  end
end
