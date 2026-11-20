# frozen_string_literal: true

require "time"
require_relative "episode_package_contract"
require_relative "episode_package_draft_store"
require_relative "episode_source_catalog_store"

class EpisodePackageApprovalService
  Result = Data.define(:status, :package_id, :package_sha256, :error_codes) do
    def approved? = status == "approved_for_render"
  end

  def initialize(store: EpisodePackageDraftStore.new, catalog_store: EpisodeSourceCatalogStore, clock: -> { Time.now.utc })
    @store = store
    @catalog_store = catalog_store
    @clock = clock
  end

  def approve(package_id:, expected_package_sha256:)
    record = @store.read(package_id)
    return result("held", package_id, error_codes: ["package_unavailable"]) unless record
    return result("held", package_id, error_codes: ["fact_check_selection_required"]) unless record["status"] == "selected_for_fact_check"
    return result("held", package_id, error_codes: ["stale_package_hash"]) unless record["package_sha256"] == expected_package_sha256

    package = record.fetch("package").deep_dup
    package.fetch("release")["status"] = "approved"
    catalog = @catalog_store.read
    validation = EpisodePackageContract.validate(package, release_ready: true, source_catalog: catalog)
    return result("held", package_id, error_codes: validation.error_codes) unless validation.valid?

    saved = @store.approve_for_render(
      package_id: package_id, expected_package_sha256: expected_package_sha256,
      source_catalog: @catalog_store.read, reviewed_at: @clock.call
    )
    return result("held", package_id, error_codes: ["stale_or_invalid_approval"]) unless saved

    approved = @store.read(package_id)
    result("approved_for_render", package_id, package_sha256: approved.fetch("package_sha256"))
  rescue StandardError
    result("held", package_id, error_codes: ["package_approval_failed"])
  end

  private

  def result(status, package_id, package_sha256: nil, error_codes: [])
    Result.new(status: status, package_id: package_id, package_sha256: package_sha256, error_codes: error_codes.freeze)
  end
end
