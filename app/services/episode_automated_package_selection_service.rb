# frozen_string_literal: true

require_relative "episode_package_draft_store"

class EpisodeAutomatedPackageSelectionService
  POLICY_ID = EpisodePackageDraftStore::AUTOMATED_SELECTION_POLICY_ID

  Result = Data.define(:status, :error_code) do
    def selected? = status == "selected_for_fact_check"
  end

  def initialize(store: EpisodePackageDraftStore.new, clock: -> { Time.now.utc })
    @store = store
    @clock = clock
  end

  def select(package_id:, expected_package_sha256:)
    saved = @store.automated_select_for_fact_check(
      package_id: package_id,
      expected_package_sha256: expected_package_sha256,
      policy_id: POLICY_ID,
      reviewed_at: @clock.call
    )
    return Result.new(status: "held", error_code: "package_selection_rejected") unless saved

    Result.new(status: "selected_for_fact_check", error_code: nil)
  rescue StandardError
    Result.new(status: "held", error_code: "package_selection_failed")
  end
end
