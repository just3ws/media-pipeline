# frozen_string_literal: true

module Types
  class MediaAssetType < Types::BaseObject
    description "A video or audio media asset managed by the publication pipeline"

    field :id, ID, null: false
    field :media_target_id, Integer, null: false
    field :filename, String, null: false
    field :file_path, String, null: true
    field :file_size_bytes, Integer, null: true
    field :status, String, null: false
    field :title, String, null: true
    field :description, String, null: true
    field :tags, [String], null: true
    field :privacy, String, null: true
    field :video_id, String, null: true
    field :youtube_playlist_id, String, null: true
    field :error_message, String, null: true
    field :error_context, String, null: true
    field :transcript_text, String, null: true
    field :transcript_vtt, String, null: true
    field :created_at, GraphQL::Types::ISO8601DateTime, null: false
    field :updated_at, GraphQL::Types::ISO8601DateTime, null: false

    field :media_target, Types::MediaTargetType, null: true
  end
end
