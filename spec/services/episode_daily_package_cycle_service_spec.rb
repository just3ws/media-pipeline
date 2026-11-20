# frozen_string_literal: true

require "rails_helper"
require "tmpdir"

RSpec.describe EpisodeDailyPackageCycleService do
  let(:cycle_key) { "2026-11-19" }
  let(:now) { Time.iso8601("2026-11-19T14:00:00Z") }
  let(:research_run_id) { "episode-run-#{"a" * 32}" }
  let(:package_id) { "episode-#{"b" * 24}" }
  let(:package_sha256) { "c" * 64 }
  let(:research_run) do
    { "run_id" => research_run_id, "review" => { "reviewer_kind" => "automated", "status" => "selected_for_fact_check" } }
  end
  let(:candidate_package) do
    { "package_id" => package_id, "package_sha256" => package_sha256, "status" => "candidate",
      "review" => nil, "package" => { "query" => { "research_run_id" => research_run_id } } }
  end
  let(:selected_package) do
    candidate_package.merge("status" => "selected_for_fact_check", "review" => {
      "reviewer_kind" => "automated", "policy_id" => EpisodePackageDraftStore::AUTOMATED_SELECTION_POLICY_ID
    })
  end
  let(:approved_package) do
    selected_package.merge("status" => "approved_for_render", "review" => {
      "reviewer_kind" => "automated", "policy_id" => EpisodePackageDraftStore::AUTOMATED_RELEASE_POLICY_ID,
      "package_sha256" => package_sha256
    })
  end

  around do |example|
    Dir.mktmpdir("episode-package-cycle-") do |root|
      @cycle_store = EpisodeDailyCycleStore.new(storage_root: root)
      example.run
    end
  end

  def candidate_cycle
    @cycle_store.claim(cycle_key: cycle_key, trigger: "manual", now: now)
    @cycle_store.advance(cycle_key: cycle_key, status: "researching", now: now + 1.minute)
    @cycle_store.advance(cycle_key: cycle_key, status: "candidate_ready", now: now + 2.minutes,
      evidence: { "research_run_id" => research_run_id, "draw_id" => "draw-#{"d" * 24}",
        "snapshot_id" => "snapshot-123", "source_ids" => ["src-public-1"], "sha256" => "e" * 64 })
  end

  def service(run_store:, package_store:, draft_service:, selection:, reviewer:)
    described_class.new(cycle_store: @cycle_store, run_store: run_store, package_store: package_store,
      draft_service: draft_service, selection: selection, reviewer: reviewer)
  end

  it "builds, selects, independently reviews, and checkpoints the exact approved package" do
    candidate_cycle
    run_store = double(read: research_run)
    package_store = double
    expect(package_store).to receive(:recent).with(limit: 100).and_return([])
    expect(package_store).to receive(:read).with(package_id).and_return(candidate_package, selected_package, approved_package)
    draft_service = double(build: double(created?: true, package_id: package_id, error_code: nil))
    selection = double(select: double(selected?: true))
    reviewer = double(approve_for_render: double(approved?: true, package_id: package_id, package_sha256: package_sha256))

    result = service(run_store: run_store, package_store: package_store, draft_service: draft_service,
      selection: selection, reviewer: reviewer).run(cycle_key: cycle_key, now: now + 3.minutes)

    expect(result).to have_attributes(status: "package_ready", package_id: package_id, package_sha256: package_sha256)
    expect(@cycle_store.read(cycle_key).fetch("status")).to eq("package_ready")
  end

  it "recovers an approved package after interruption without selecting or reviewing it again" do
    candidate_cycle
    @cycle_store.advance(cycle_key: cycle_key, status: "packaging", now: now + 3.minutes)
    run_store = double(read: research_run)
    package_store = double(recent: [approved_package], read: approved_package)
    draft_service = double
    selection = double
    reviewer = double
    expect(draft_service).not_to receive(:build)
    expect(selection).not_to receive(:select)
    expect(reviewer).not_to receive(:approve_for_render)

    result = service(run_store: run_store, package_store: package_store, draft_service: draft_service,
      selection: selection, reviewer: reviewer).run(cycle_key: cycle_key, now: now + 34.minutes)

    expect(result).to have_attributes(status: "package_ready", package_id: package_id)
    expect(@cycle_store.read(cycle_key).fetch("attempts")).to eq(2)
  end
end
