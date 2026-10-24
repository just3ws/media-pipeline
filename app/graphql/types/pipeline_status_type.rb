# frozen_string_literal: true

module Types
  class PipelineStatusType < Types::BaseObject
    description "Real-time pipeline health, queue metrics, and telemetry status"

    field :service, String, null: false
    field :timestamp, GraphQL::Types::ISO8601DateTime, null: false
    field :port, Integer, null: false
    field :host, String, null: false
    field :queues, Types::QueueMetricsType, null: false
    field :targets, [Types::MediaTargetType], null: false
    field :recent_events, [Types::MediaAssetType], null: false
  end
end
