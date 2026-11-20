# frozen_string_literal: true

require "rails_helper"

RSpec.describe EpisodeDailyCycleJob, type: :job do
  let(:cycle_key) { "2026-11-19" }

  it "runs research, package review, render review, and Drive handoff in order" do
    store = instance_double(EpisodeDailyCycleStore, read: nil)
    expect(EpisodeDailyCycleStore).to receive(:new).and_return(store)
    expect(store).to receive(:read).ordered.with(cycle_key).and_return(nil)
    expect(EpisodeDailyResearchCycleService).to receive(:new).ordered.and_return(
      double(run: EpisodeDailyResearchCycleService::Result.new("candidate_ready", cycle_key, "episode-run-#{"a" * 32}", nil))
    )
    expect(store).to receive(:read).ordered.with(cycle_key).and_return({ "status" => "candidate_ready", "events" => [] })
    expect(EpisodeDailyPackageCycleService).to receive(:new).ordered.and_return(
      double(run: EpisodeDailyPackageCycleService::Result.new("package_ready", cycle_key, "episode-#{"b" * 24}", "c" * 64, nil))
    )
    expect(store).to receive(:read).ordered.with(cycle_key).and_return({
      "status" => "package_ready", "events" => [{ "status" => "package_ready", "evidence" => { "package_id" => "episode-#{"b" * 24}" } }]
    })
    expect(EpisodeDailyMediaCycleService).to receive(:new).ordered.and_return(
      double(run: EpisodeDailyMediaCycleService::Result.new("staged", cycle_key, "render-#{"d" * 24}", "episode.mp4", "https://www.just3ws.com/ai/series/ramblin-aimblin/episode/", nil))
    )

    result = described_class.new.perform(cycle_key, trigger: "manual")

    expect(result).to have_attributes(status: "staged", cycle_key: cycle_key,
      filename: "episode.mp4", error_code: nil)
  end

  it "does not continue to package or media work after research holds" do
    store = instance_double(EpisodeDailyCycleStore, read: nil)
    allow(EpisodeDailyCycleStore).to receive(:new).and_return(store)
    expect(store).to receive(:read).with(cycle_key).and_return(nil)
    expect(EpisodeDailyResearchCycleService).to receive(:new).and_return(
      double(run: EpisodeDailyResearchCycleService::Result.new("held", cycle_key, nil, "source_content_review_required"))
    )
    expect(EpisodeDailyPackageCycleService).not_to receive(:new)
    expect(EpisodeDailyMediaCycleService).not_to receive(:new)

    result = described_class.new.perform(cycle_key, trigger: "manual")

    expect(result).to have_attributes(status: "held", error_code: "source_content_review_required")
  end
end
