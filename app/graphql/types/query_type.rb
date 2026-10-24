# frozen_string_literal: true

module Types
  class QueryType < Types::BaseObject
    description "Root query type for the Media Pipeline GraphQL schema"

    field :pipeline_status, Types::PipelineStatusType, null: false,
      description: "Returns aggregated queue telemetry and system status"

    def pipeline_status
      payload = PipelineStatusService.payload
      {
        service: payload[:service],
        timestamp: payload[:timestamp],
        port: payload[:port],
        host: payload[:host],
        queues: payload[:queues],
        targets: MediaTarget.all,
        recent_events: MediaAsset.order(updated_at: :desc).limit(10)
      }
    end

    field :media_targets, [Types::MediaTargetType], null: false,
      description: "List all registered series targets"

    def media_targets
      MediaTarget.all
    end

    field :media_target, Types::MediaTargetType, null: true,
      description: "Find a single series target by its slug" do
      argument :slug, String, required: true
    end

    def media_target(slug:)
      MediaTarget.find_by(slug: slug)
    end

    field :media_assets, [Types::MediaAssetType], null: false,
      description: "List media assets with optional status filtering" do
      argument :status, String, required: false
      argument :limit, Integer, required: false, default_value: 50
    end

    def media_assets(status: nil, limit: 50)
      scope = MediaAsset.order(updated_at: :desc).limit(limit)
      scope = scope.where(status: status) if status.present?
      scope
    end

    field :media_asset, Types::MediaAssetType, null: true,
      description: "Find a single media asset by primary key ID" do
      argument :id, ID, required: true
    end

    def media_asset(id:)
      MediaAsset.find_by(id: id)
    end
  end
end
