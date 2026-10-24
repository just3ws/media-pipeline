# frozen_string_literal: true

module Mutations
  class TriggerScan < BaseMutation
    description "Trigger an immediate scan of Maildir ingress queues"

    field :status, String, null: false
    field :message, String, null: false

    def resolve
      ScanIntakeQueuesJob.perform_later
      {
        status: "enqueued",
        message: "ScanIntakeQueuesJob scheduled"
      }
    end
  end
end
