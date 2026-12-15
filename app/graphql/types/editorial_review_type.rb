# frozen_string_literal: true

module Types
  class EditorialReviewType < Types::BaseObject
    description "Human editorial clearance record bound to a MediaAsset"

    field :id, ID, null: false
    field :decision, String, null: false
    field :recording_quality, String, null: false
    field :consent_status, String, null: false
    field :rights_status, String, null: false
    field :sensitive_content_status, String, null: false
    field :metadata_approved, Boolean, null: false
    field :reviewer, String, null: false
    field :rationale, String, null: false
    field :reviewed_at, GraphQL::Types::ISO8601DateTime, null: false
  end
end
