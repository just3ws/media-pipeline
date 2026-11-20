# frozen_string_literal: true

module Types
  class QueueMetricsType < Types::BaseObject
    description "Aggregated queue counts across the publication pipeline"

    field :pending, Integer, null: false
    field :staged, Integer, null: false
    field :hydrating, Integer, null: false
    field :processing, Integer, null: false
    field :enriching, Integer, null: true
    field :enriched, Integer, null: true
    field :quota_wait, Integer, null: true
    field :publishing, Integer, null: true
    field :blocked, Integer, null: false
    field :failed, Integer, null: false
    field :processed, Integer, null: false
  end
end
