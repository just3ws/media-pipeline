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
    field :evergreen, Boolean, null: false, description: "Whether the asset is pinned as evergreen and exempt from rolling-horizon ephemerality"
    field :video_id, String, null: true
    field :youtube_playlist_id, String, null: true
    field :error_message, String, null: true
    field :error_context, String, null: true
    field :transcript_text, String, null: true
    field :transcript_vtt, String, null: true
    field :social_copy, String, null: true, description: "Pre-formatted social broadcast copy"
    field :publication_notes, String, null: true, description: "Internal production and editorial notes"
    field :lessons_learned, String, null: true, description: "Technical and operational lessons learned for the knowledge base"
    field :published_at, GraphQL::Types::ISO8601DateTime, null: true, description: "Original publication timestamp"
    field :created_at, GraphQL::Types::ISO8601DateTime, null: false
    field :updated_at, GraphQL::Types::ISO8601DateTime, null: false

    field :media_target, Types::MediaTargetType, null: true
    field :editorial_review, Types::EditorialReviewType, null: true
    field :youtube_video, Types::YoutubeVideoType, null: true
    field :latest_panoramic_run, Types::PanoramicRunType, null: true

    def media_target
      dataloader.with(Sources::RecordByColumn, MediaTarget, :id).load(object.media_target_id)
    end

    def editorial_review
      dataloader.with(Sources::RecordByColumn, EditorialReview, :media_asset_id).load(object.id)
    end

    def youtube_video
      dataloader.with(Sources::RecordByColumn, YoutubeVideo, :media_asset_id).load(object.id)
    end

    def latest_panoramic_run
      dataloader.with(Sources::RecordByColumn, PanoramicRun, :media_asset_id, order: { started_at: :desc }).load(object.id)
    end
  end
end
