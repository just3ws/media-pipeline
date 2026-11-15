# frozen_string_literal: true

class EditorialReview < ApplicationRecord
  DECISIONS = %w[publish publish_short hold_for_edit private_candidate discard_candidate].freeze
  RECORDING_QUALITIES = %w[complete short_form incomplete].freeze
  CONSENT_STATUSES = %w[confirmed not_applicable needs_review].freeze
  RIGHTS_STATUSES = %w[cleared not_applicable needs_review].freeze
  SENSITIVE_CONTENT_STATUSES = %w[cleared needs_edit hold].freeze

  belongs_to :media_asset

  validates :decision, inclusion: { in: DECISIONS }
  validates :recording_quality, inclusion: { in: RECORDING_QUALITIES }
  validates :consent_status, inclusion: { in: CONSENT_STATUSES }
  validates :rights_status, inclusion: { in: RIGHTS_STATUSES }
  validates :sensitive_content_status, inclusion: { in: SENSITIVE_CONTENT_STATUSES }
  validates :reviewer, :rationale, :reviewed_at, presence: true

  def publication_cleared?
    decision.in?(%w[publish publish_short]) &&
      recording_quality.in?(%w[complete short_form]) &&
      consent_status.in?(%w[confirmed not_applicable]) &&
      rights_status.in?(%w[cleared not_applicable]) &&
      sensitive_content_status == "cleared" && metadata_approved?
  end
end
