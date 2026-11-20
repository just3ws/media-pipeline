# frozen_string_literal: true

require "digest"
require "json"

class EpisodeSourceCatalogSnapshot
  SNAPSHOT_FIELDS = %w[
    source_id canonical_url content_revision index_revision parent_source_id kind visibility eligibility rights consent topics locators
    approved_by approved_at approval_policy_ids reviewed_by reviewed_at review_policy_ids review_hold_code
  ].freeze

  def self.id(sources)
    stable_records = Array(sources).sort_by { |source| source.fetch("source_id") }
      .map { |source| source.slice(*SNAPSHOT_FIELDS) }
    "catalog-#{Digest::SHA256.hexdigest(JSON.generate(stable_records))[0, 24]}"
  end
end
