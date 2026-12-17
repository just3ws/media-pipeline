# frozen_string_literal: true

# == Schema Information
#
# | Column | Type | Null | Notes |
# |---|---|---|---|
# | id | integer | false | Primary key |
# | panoramic_run_id | uuid | false | Owning Panoramic run |
# | media_asset_event_id | integer | false | Canonical event evidence |
# | journey_id | uuid | false | Stable identity across executions |
# | correlation_id | uuid | false | Asynchronous message correlation |
# | checkpoint_id | string | false | Stable measurement seam |
# | stage | string | false | Workflow stage |
# | component | string | false | Emitting component |
# | surface_flow_id | string | true | Declared cross-cutting flow emitting this boundary |
# | surface | string | true | Runtime surface category |
# | route_id | string | true | Gate or branch identifier |
# | decision | string | true | Continue or offramp decision |
# | reason_code | string | true | Bounded decision reason |
# | disposition | string | true | Continued, held, deferred, rejected, or failed |
# | outcome | string | false | Observed checkpoint result |
# | attempt | integer | false | Attempt ordinal within run/checkpoint |
# | duration_ms | decimal | true | Checkpoint execution duration |
# | queue_wait_ms | decimal | true | Queue wait measured at job entry |
# | time_since_previous_ms | decimal | true | Time since previous marker in run |
# | handoff_latency_ms | decimal | true | Time from prior checkpoint to this checkpoint |
# | workflow_context | jsonb | false | Safe entry provenance and gate history carried across checkpoints |
# | gate_id | string | true | Stable flow node identifier for gateway markers |
# | code_location | jsonb | false | Repository-relative instrumentation call site |
# | observed_at | datetime | false | Observation time |
#
class PanoramicObservation < ApplicationRecord
  BOUNDARY_ROLES = %w[ingress egress handoff error gate checkpoint].freeze

  belongs_to :panoramic_run
  belongs_to :media_asset_event, optional: true

  before_validation :assign_observation_uuid, on: :create

  validates :observation_uuid, :checkpoint_id, :stage, :component, :outcome, :observed_at, presence: true
  validates :boundary_role, inclusion: { in: BOUNDARY_ROLES }, allow_nil: true
  validates :workflow_context, presence: true
  validates :attempt, numericality: { only_integer: true, greater_than: 0 }

  private

  def assign_observation_uuid
    self.observation_uuid ||= SecureRandom.uuid
  end
end
