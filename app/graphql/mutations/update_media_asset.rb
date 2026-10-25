# frozen_string_literal: true

module Mutations
  class UpdateMediaAsset < BaseMutation
    description "Updates media asset metadata, social copy, lessons learned, and optionally propagates to YouTube"

    argument :id, ID, required: true
    argument :title, String, required: false
    argument :description, String, required: false
    argument :social_copy, String, required: false
    argument :lessons_learned, String, required: false
    argument :publication_notes, String, required: false
    argument :privacy, String, required: false
    argument :propagate_to_youtube, Boolean, required: false, default_value: true

    field :media_asset, Types::MediaAssetType, null: true
    field :youtube_propagated, Boolean, null: false
    field :errors, [String], null: false

    def resolve(id:, propagate_to_youtube: true, **attrs)
      asset = MediaAsset.find_by(id: id)
      return { media_asset: nil, youtube_propagated: false, errors: ["Asset with ID #{id} not found"] } unless asset

      cleaned_attrs = attrs.compact
      if asset.update(cleaned_attrs)
        propagated = false
        if propagate_to_youtube && asset.video_id.present?
          begin
            asset.sync_to_youtube!
            propagated = true
          rescue StandardError => e
            return { media_asset: asset, youtube_propagated: false, errors: ["Saved locally, but YouTube propagation failed: #{e.message}"] }
          end
        end

        asset.export_sidecar_yaml! if asset.file_path.present?
        { media_asset: asset, youtube_propagated: propagated, errors: [] }
      else
        { media_asset: asset, youtube_propagated: false, errors: asset.errors.full_messages }
      end
    end
  end
end
