# frozen_string_literal: true

# == Schema Information
#
# | Column | Type | Null | Notes |
# |---|---|---|---|
# | id | uuid | false | Stable Panoramic run ID |
# | media_asset_id | integer | false | MediaAsset owning the process run |
# | journey_id | uuid | false | Stable identity across executions |
# | correlation_id | uuid | false | Identifier propagated across async messages |
# | workflow_id | string | false | Stable comparable workflow identity |
# | flow_id | string | false | Immutable workflow contract identity |
# | surface_flow_id | string | true | Cross-cutting process surface emitting this run |
# | contract_version | integer | false | Evidence envelope version |
# | run_class | string | false | `operational` or `control` cohort |
# | intent_id | string | false | Declared run purpose |
# | actor_kind | string | false | Initiating actor category |
# | trigger | string | false | Safe trigger category |
# | fixture_key | string | true | Stable synthetic/control fixture key |
# | code_revision | string | true | Application revision at run start |
# | baseline_run_id | uuid | true | Optional comparison baseline |
# | status | string | false | running, held, completed, or failed |
# | started_at | datetime | false | Run start time |
# | completed_at | datetime | true | Terminal run time (success or failure) |
# | path_duration_ms | decimal | true | Trigger-to-terminal execution duration |
#
class PanoramicRun < ApplicationRecord
  belongs_to :media_asset, optional: true
  belongs_to :transcription_job, optional: true
  belongs_to :parent_run, class_name: "PanoramicRun", optional: true
  has_many :child_runs, class_name: "PanoramicRun", foreign_key: :parent_run_id,
           dependent: :nullify, inverse_of: :parent_run
  belongs_to :baseline_run, class_name: "PanoramicRun", optional: true
  has_many :baseline_dependents, class_name: "PanoramicRun", foreign_key: :baseline_run_id, dependent: :nullify
  has_many :panoramic_observations, dependent: :delete_all
  has_many :pipeline_error_occurrences, dependent: :restrict_with_exception

  enum :status, { running: "running", held: "held", completed: "completed", failed: "failed", canceled: "canceled", interrupted: "interrupted", duplicate: "duplicate" }

  validates :workflow_id, :flow_id, :run_class, :intent_id, :actor_kind, :trigger, :started_at, presence: true
  validates :run_class, inclusion: { in: %w[operational control] }
end
