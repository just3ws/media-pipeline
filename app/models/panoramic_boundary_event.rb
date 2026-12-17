# frozen_string_literal: true

class PanoramicBoundaryEvent < ApplicationRecord
  ROLES = %w[ingress egress error].freeze
  belongs_to :panoramic_run, optional: true

  validates :event_uuid, :boundary_pair_id, :boundary_role, :surface, :boundary_uri,
    :trigger, :actor_kind, :outcome, :observed_at, presence: true
  validates :boundary_role, inclusion: { in: ROLES }
  before_update :prevent_mutation
  before_destroy :prevent_mutation

  def self.for_runs(run_ids)
    ids = Array(run_ids).compact
    pair_ids = where(panoramic_run_id: ids).distinct.pluck(:boundary_pair_id)
    where(boundary_pair_id: pair_ids).order(:observed_at, :id)
  end

  private

  def prevent_mutation
    raise ActiveRecord::ReadOnlyRecord, "Panoramic boundary events are append-only evidence"
  end
end
