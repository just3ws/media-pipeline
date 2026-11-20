# frozen_string_literal: true

require_relative "episode_research_run_store"

class EpisodeAutomatedResearchSelectionService
  POLICY_ID = EpisodeResearchRunStore::AUTOMATED_SELECTION_POLICY_ID

  Result = Data.define(:status, :error_code) do
    def selected? = status == "selected_for_fact_check"
  end

  def initialize(run_store: EpisodeResearchRunStore.new, clock: -> { Time.now.utc })
    @run_store = run_store
    @clock = clock
  end

  def select(run_id:, expected_result_sha256:)
    saved = @run_store.automated_select_for_fact_check(
      run_id: run_id,
      expected_result_sha256: expected_result_sha256,
      policy_id: POLICY_ID,
      reviewed_at: @clock.call
    )
    return Result.new(status: "held", error_code: "candidate_selection_rejected") unless saved

    Result.new(status: "selected_for_fact_check", error_code: nil)
  rescue StandardError
    Result.new(status: "held", error_code: "candidate_selection_failed")
  end
end
