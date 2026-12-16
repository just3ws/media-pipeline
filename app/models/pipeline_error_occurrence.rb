# frozen_string_literal: true

class PipelineErrorOccurrence < ApplicationRecord
  belongs_to :pipeline_error
  belongs_to :media_asset, optional: true
  belongs_to :panoramic_run, optional: true

  validates :error_uuid, :occurred_at, presence: true

  before_validation :assign_error_uuid, on: :create

  private

  def assign_error_uuid
    self.error_uuid ||= SecureRandom.uuid
  end
end
