# frozen_string_literal: true

module Types
  class MutationType < Types::BaseObject
    description "Root mutation type for the Media Pipeline GraphQL schema"

    field :trigger_scan, mutation: Mutations::TriggerScan
    field :sync_targets, mutation: Mutations::SyncTargets
    field :retry_asset, mutation: Mutations::RetryAsset
    field :update_media_asset, mutation: Mutations::UpdateMediaAsset
  end
end
