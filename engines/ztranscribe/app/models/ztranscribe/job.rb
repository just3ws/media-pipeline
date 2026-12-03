# frozen_string_literal: true

require "digest"

module Ztranscribe
  class Job < Record
    self.table_name = "jobs"
    self.inheritance_column = :_type_disabled

    def self.enqueue_idempotent!(type:, payload:, priority: 10, fingerprint:)
      upsert(
        {
          type: type,
          payload: payload,
          priority: priority,
          fingerprint: fingerprint,
          status: "pending",
          attempts: 0,
          next_run_at: Time.current
        },
        unique_by: :fingerprint
      )
    end
  end
end
