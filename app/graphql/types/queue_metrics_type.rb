# frozen_string_literal: true

module Types
  class QueueMetricsType < Types::BaseObject
    description "Aggregated queue counts across the publication pipeline"

    field :pending, Integer, null: false
    field :processing, Integer, null: false
    field :blocked, Integer, null: false
    field :failed, Integer, null: false
    field :processed, Integer, null: false
  end
end
