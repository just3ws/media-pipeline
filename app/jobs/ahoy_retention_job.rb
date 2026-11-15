# frozen_string_literal: true

# Removes first-party analytics records after their documented retention window.
class AhoyRetentionJob < ApplicationJob
  queue_as :default

  RETENTION_DAYS = 90

  def perform
    cutoff = RETENTION_DAYS.days.ago
    deleted_events = Ahoy::Event.where("time < ?", cutoff).in_batches.delete_all
    deleted_visits = Ahoy::Visit.where("started_at < ?", cutoff)
      .where.not(id: Ahoy::Event.where("time >= ?", cutoff).select(:visit_id))
      .in_batches.delete_all

    Rails.logger.info(
      "type:ahoy_retention\tstatus:completed\tretention_days:#{RETENTION_DAYS}" \
      "\tevents_deleted:#{deleted_events}\tvisits_deleted:#{deleted_visits}"
    )
  end
end
