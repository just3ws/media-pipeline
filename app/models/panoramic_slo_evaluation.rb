# frozen_string_literal: true

# == Schema Information
#
# | Column | Type | Null | Notes |
# |---|---|---|---|
# | id | integer | false | Primary key |
# | policy_id | string | false | SLO policy identity |
# | policy_version | integer | false | Immutable policy revision |
# | workflow_id | string | false | Stable workflow identity |
# | flow_id | string | false | Workflow contract evaluated |
# | checkpoint_id | string | true | Null for whole-workflow objective |
# | window_started_at | datetime | false | Evaluation window start |
# | window_ended_at | datetime | false | Evaluation window end |
# | state | string | false | calibration, insufficient_data, met, or breached |
# | sample_count | integer | false | Eligible observations |
# | observed_value | decimal | true | Measured SLI value |
# | target_value | decimal | true | Configured objective, if active |
# | details | json | false | Bounded safe evaluation context |
# | alerted_at | datetime | true | Alert transition deduplication marker |
#
class PanoramicSloEvaluation < ApplicationRecord
  STATES = %w[calibration insufficient_data met breached].freeze

  validates :policy_id, :workflow_id, :flow_id, :window_started_at, :window_ended_at, :state, presence: true
  validates :state, inclusion: { in: STATES }
  validates :sample_count, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
end
