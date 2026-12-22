# frozen_string_literal: true

require "panoramic_view/active_record_append_only"

class PanoramicBoundaryEvent < ApplicationRecord
  include PanoramicView::ActiveRecordAppendOnly

  ROLES = %w[ingress egress error].freeze
  belongs_to :panoramic_run, optional: true

  validates :event_uuid, :boundary_pair_id, :boundary_role, :surface, :boundary_uri,
    :trigger, :actor_kind, :outcome, :observed_at, presence: true
  validates :boundary_role, inclusion: { in: ROLES }

  def self.for_runs(run_ids)
    ids = Array(run_ids).compact
    pair_ids = where(panoramic_run_id: ids).distinct.pluck(:boundary_pair_id)
    where(boundary_pair_id: pair_ids).order(:observed_at, :id)
  end
end
