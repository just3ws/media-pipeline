# frozen_string_literal: true

module Types
  class YoutubeVideoType < Types::BaseObject
    description "Sovereign YouTube datalake record for a published video"

    field :id, ID, null: false
    field :video_id, String, null: false
    field :title, String, null: true
    field :privacy_status, String, null: true
    field :upload_status, String, null: true
    field :view_count, Integer, null: false
    field :like_count, Integer, null: false
    field :comment_count, Integer, null: false
    field :duration_seconds, Integer, null: true
    field :playlist_ids, [String], null: false
    field :published_at, GraphQL::Types::ISO8601DateTime, null: true
    field :synced_at, GraphQL::Types::ISO8601DateTime, null: true
  end
end
