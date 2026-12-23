# frozen_string_literal: true

# Safely previews and reconciles orphaned operational Panoramic runs stuck in
# running state and append-only boundary ingress pairs whose owning run has
# already reached a terminal state without an egress or error pair.
class PanoramicReconciliationService
  TERMINAL_RUN_STATUSES = %w[completed failed canceled interrupted duplicate].freeze

  class << self
    def reconcile(stale_run_hours: 24, open_pair_minutes: 60, apply: false)
      now = Time.current
      stale_runs = stale_running_scope(now: now, stale_run_hours: stale_run_hours).includes(:media_asset).to_a
      terminal_ingresses = terminal_unclosed_ingresses(now: now, open_pair_minutes: open_pair_minutes)

      reconciled_runs = []
      closed_pairs = []

      if apply
        PanoramicRun.transaction do
          stale_runs.each do |run|
            target_status = run.media_asset&.canceled? ? "canceled" : "interrupted"
            run.update!(status: target_status, completed_at: now)
            reconciled_runs << run_summary(run, target_status: target_status)
          end

          terminal_ingresses.each do |ingress|
            closure = PanoramicBoundaryEvent.create!(
              panoramic_run_id: ingress.panoramic_run_id,
              event_uuid: SecureRandom.uuid,
              boundary_pair_id: ingress.boundary_pair_id,
              boundary_role: "error",
              surface_flow_id: ingress.surface_flow_id,
              surface: ingress.surface,
              boundary_uri: ingress.boundary_uri,
              trigger: "panoramic_reconcile",
              actor_kind: "operator",
              outcome: "interrupted",
              error_type: "dead_man_timeout",
              causation_id: ingress.event_uuid,
              observed_at: now
            )
            closed_pairs << pair_summary(ingress, closure_event_uuid: closure.event_uuid)
          end
        end
      else
        stale_runs.each do |run|
          target_status = run.media_asset&.canceled? ? "canceled" : "interrupted"
          reconciled_runs << run_summary(run, target_status: target_status)
        end
        terminal_ingresses.each do |ingress|
          closed_pairs << pair_summary(ingress)
        end
      end

      {
        mode: apply ? "applied" : "dry_run",
        reconciled_at: now.utc.iso8601,
        stale_run_hours: stale_run_hours,
        open_pair_minutes: open_pair_minutes,
        stale_running_runs_count: reconciled_runs.size,
        unclosed_terminal_pairs_count: closed_pairs.size,
        stale_running_runs: reconciled_runs.first(25),
        closed_boundary_pairs: closed_pairs.first(25)
      }
    end

    private

    def stale_running_scope(now:, stale_run_hours:)
      PanoramicRun.where(run_class: "operational", status: "running")
        .where("started_at < ?", now - stale_run_hours.hours)
        .order(:started_at)
    end

    def terminal_unclosed_ingresses(now:, open_pair_minutes:)
      closed_pair_ids = PanoramicBoundaryEvent.where(boundary_role: %w[egress error]).select(:boundary_pair_id)
      open_ingresses = PanoramicBoundaryEvent.includes(:panoramic_run)
        .where(boundary_role: "ingress")
        .where.not(boundary_pair_id: closed_pair_ids)
        .where("observed_at < ?", now - open_pair_minutes.minutes)
        .order(:observed_at)
        .to_a

      open_ingresses.select { |ev| TERMINAL_RUN_STATUSES.include?(ev.panoramic_run&.status) }
    end

    def run_summary(run, target_status:)
      {
        run_id: run.id.to_s,
        flow_id: run.flow_id,
        media_asset_id: run.media_asset_id,
        previous_status: "running",
        target_status: target_status,
        started_at: run.started_at.utc.iso8601
      }
    end

    def pair_summary(ingress, closure_event_uuid: nil)
      {
        boundary_pair_id: ingress.boundary_pair_id,
        run_id: ingress.panoramic_run_id&.to_s,
        media_asset_id: ingress.panoramic_run&.media_asset_id,
        surface_flow_id: ingress.surface_flow_id,
        boundary_uri: ingress.boundary_uri,
        observed_at: ingress.observed_at.utc.iso8601,
        closure_event_uuid: closure_event_uuid
      }.compact
    end
  end
end
