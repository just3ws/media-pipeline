# frozen_string_literal: true

module Mutations
  class RetryAsset < BaseMutation
    description "Re-enqueue a failed or blocked asset for ingestion and processing"

    argument :id, ID, required: true

    field :asset, Types::MediaAssetType, null: true
    field :success, Boolean, null: false
    field :errors, [String], null: false

    def resolve(id:)
      asset = MediaAsset.find_by(id: id)
      return { asset: nil, success: false, errors: ["Asset not found with ID #{id}"] } unless asset

      if asset.may_queue_for_ingest?
        asset.queue_for_ingest!
      else
        raise GraphQL::ExecutionError, "Restore canceled assets or reprocess the canonical asset explicitly." if asset.canceled? || asset.duplicate?
        asset.update!(status: "pending")
      end

      ProcessMediaAssetJob.perform_later(asset.id)
      { asset: asset, success: true, errors: [] }
    end
  end
end
