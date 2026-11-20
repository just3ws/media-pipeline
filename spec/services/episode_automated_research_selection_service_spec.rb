# frozen_string_literal: true

require "rails_helper"

RSpec.describe EpisodeAutomatedResearchSelectionService do
  it "records structural selection as automated and hash-bound" do
    store = instance_double(EpisodeResearchRunStore, automated_select_for_fact_check: true)
    service = described_class.new(run_store: store, clock: -> { Time.utc(2026, 11, 19, 12) })

    expect(store).to receive(:automated_select_for_fact_check).with(
      run_id: "episode-run-#{"a" * 32}", expected_result_sha256: "b" * 64,
      policy_id: described_class::POLICY_ID, reviewed_at: Time.utc(2026, 11, 19, 12)
    ).and_return(true)
    result = service.select(run_id: "episode-run-#{"a" * 32}", expected_result_sha256: "b" * 64)

    expect(result.status).to eq("selected_for_fact_check")
    expect(result.error_code).to be_nil
  end

  it "holds when the exact result cannot be selected" do
    store = instance_double(EpisodeResearchRunStore, automated_select_for_fact_check: false)
    result = described_class.new(run_store: store).select(
      run_id: "episode-run-#{"a" * 32}", expected_result_sha256: "b" * 64
    )

    expect(result.status).to eq("held")
    expect(result.error_code).to eq("candidate_selection_rejected")
  end
end
