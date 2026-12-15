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
      clamped = limit.to_i.clamp(1, 200)
      scope = MediaAsset.includes(:media_target).order(updated_at: :desc).limit(clamped)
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

    field :youtube_datalake, GraphQL::Types::JSON, null: false,
      description: "Sovereign YouTube datalake summary (0 YouTube API units)" do
      argument :limit, Integer, required: false, default_value: 20
    end

    def youtube_datalake(limit: 20)
      PipelineInquiryService.datalake(limit: limit.to_i.clamp(1, 100))
    end

    field :metadata_drift, GraphQL::Types::JSON, null: false,
      description: "Local catalog vs YouTube datalake drift report" do
      argument :target, String, required: false
      argument :limit, Integer, required: false, default_value: 50
    end

    def metadata_drift(target: nil, limit: 50)
      PipelineInquiryService.drift(target: target.presence, limit: limit.to_i.clamp(1, 200))
    end

    field :publish_plan, GraphQL::Types::JSON, null: false,
      description: "Quota-aware multi-day YouTube publication plan" do
      argument :target, String, required: false
      argument :include_captions, Boolean, required: false, default_value: true
    end

    def publish_plan(target: nil, include_captions: true)
      PipelineInquiryService.plan(target: target.presence, include_captions: include_captions)
    end

    field :playlist_taxonomy, GraphQL::Types::JSON, null: false,
      description: "Three-tier YouTube playlist taxonomy classification"

    def playlist_taxonomy
      PipelineInquiryService.taxonomy
    end

    field :panoramic_runs, [Types::PanoramicRunType], null: false,
      description: "Recent Panoramic View workflow runs" do
      argument :flow_id, String, required: false
      argument :status, String, required: false
      argument :limit, Integer, required: false, default_value: 25
    end

    def panoramic_runs(flow_id: nil, status: nil, limit: 25)
      scope = PanoramicRun.order(started_at: :desc).limit(limit.to_i.clamp(1, 100))
      scope = scope.where(flow_id: flow_id) if flow_id.present?
      scope = scope.where(status: status) if status.present?
      scope
    end

    field :proof_certificate, GraphQL::Types::JSON, null: true,
      description: "Latest Z3 formal proof certificate from docs/proofs/proof_certificate.json"

    def proof_certificate
      path = Rails.root.join("docs/proofs/proof_certificate.json")
      path.file? ? JSON.parse(path.read) : nil
    end

    field :nist_compliance, GraphQL::Types::JSON, null: false,
      description: "Live NIST SP 800-53 Rev. 5 / CSF 2.0 configuration-driven control evaluation"

    def nist_compliance
      NistComplianceService.evaluate
    end
  end
end
