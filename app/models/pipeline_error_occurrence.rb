# frozen_string_literal: true

class PipelineErrorOccurrence < ApplicationRecord
  belongs_to :pipeline_error
  belongs_to :media_asset, optional: true
  belongs_to :panoramic_run, optional: true

  validates :error_uuid, :occurred_at, presence: true

  before_validation :assign_error_uuid, on: :create
  before_update :prevent_mutation
  before_destroy :prevent_mutation

  private

  def assign_error_uuid
    self.error_uuid ||= SecureRandom.uuid
  end

  def prevent_mutation
    raise ActiveRecord::ReadOnlyRecord, "Pipeline error occurrences are append-only evidence"
  end
end
