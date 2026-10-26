# frozen_string_literal: true

# Recurring job to optimize PostgreSQL storage and query performance,
# especially for pgvector chunks, full-text search indexes, and Ahoy analytics.
class MaintenanceVacuumJob < ApplicationJob
  queue_as :default

  TABLES_TO_VACUUM = %w[
    media_asset_chunks
    media_assets
    media_asset_events
    media_asset_versions
    ahoy_events
    ahoy_visits
  ].freeze

  def perform
    conn = ActiveRecord::Base.connection
    unless conn.adapter_name =~ /postgres/i
      Rails.logger.info "type:maintenance_vacuum\tstatus:skipped\treason:non_postgres_adapter"
      return
    end

    if conn.open_transactions.positive?
      Rails.logger.warn "type:maintenance_vacuum\tstatus:skipped\treason:open_transaction"
      return
    end

    TABLES_TO_VACUUM.each do |table|
      next unless conn.table_exists?(table)

      conn.execute("VACUUM ANALYZE #{conn.quote_table_name(table)}")
      Rails.logger.info "type:maintenance_vacuum\ttable:#{table}\tstatus:completed"
    rescue StandardError => e
      Rails.logger.warn "type:maintenance_vacuum\ttable:#{table}\tstatus:failed\terror:#{e.message}"
    end
  end
end
