# frozen_string_literal: true

module Types
  class PanoramicRunType < Types::BaseObject
    description "Durable Panoramic View execution run for a media workflow"

    field :id, ID, null: false
    field :workflow_id, String, null: false
    field :flow_id, String, null: false
    field :run_class, String, null: false
    field :intent_id, String, null: false
    field :actor_kind, String, null: false
    field :trigger, String, null: false
    field :status, String, null: false
    field :path_duration_ms, Float, null: true
    field :started_at, GraphQL::Types::ISO8601DateTime, null: false
    field :completed_at, GraphQL::Types::ISO8601DateTime, null: true
  end
end
