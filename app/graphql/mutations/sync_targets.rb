# frozen_string_literal: true

module Mutations
  class SyncTargets < BaseMutation
    description "Synchronize series targets and playlist identifiers from canonical config"

    field :status, String, null: false
    field :count, Integer, null: false

    def resolve
      TargetSyncService.sync
      {
        status: "ok",
        count: MediaTarget.count
      }
    end
  end
end
