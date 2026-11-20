# frozen_string_literal: true

require "rails_helper"

RSpec.describe EpisodeAutomatedPackageSelectionService do
  it "records an exact-hash automated candidate selection" do
    store = instance_double(EpisodePackageDraftStore, automated_select_for_fact_check: true)
    service = described_class.new(store: store, clock: -> { Time.utc(2026, 11, 19, 12) })

    expect(store).to receive(:automated_select_for_fact_check).with(
      package_id: "episode-#{"a" * 24}", expected_package_sha256: "b" * 64,
      policy_id: described_class::POLICY_ID, reviewed_at: Time.utc(2026, 11, 19, 12)
    ).and_return(true)
    result = service.select(package_id: "episode-#{"a" * 24}", expected_package_sha256: "b" * 64)

    expect(result.status).to eq("selected_for_fact_check")
    expect(result.error_code).to be_nil
  end

  it "holds when the exact package cannot be selected" do
    store = instance_double(EpisodePackageDraftStore, automated_select_for_fact_check: false)
    result = described_class.new(store: store).select(
      package_id: "episode-#{"a" * 24}", expected_package_sha256: "b" * 64
    )

    expect(result.status).to eq("held")
    expect(result.error_code).to eq("package_selection_rejected")
  end
end
