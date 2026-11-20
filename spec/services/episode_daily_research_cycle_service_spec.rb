# frozen_string_literal: true

require "rails_helper"
require "tmpdir"

RSpec.describe EpisodeDailyResearchCycleService do
  let(:now) { Time.iso8601("2026-11-19T14:00:00Z") }
  let(:cycle_key) { "2026-11-19" }
  let(:run_id) { "episode-run-#{"a" * 32}" }
  let(:run_record) do
    {
      "run_id" => run_id,
      "draw_id" => "draw-#{"b" * 24}",
      "catalog_snapshot_id" => "snapshot-123",
      "selected_source_ids" => ["src-public-1"],
      "result_sha256" => "c" * 64,
      "review" => nil
    }
  end
  let(:selected_run) do
    run_record.merge("review" => {
      "status" => "selected_for_fact_check",
      "reviewer_kind" => "automated",
      "policy_id" => EpisodeResearchRunStore::AUTOMATED_SELECTION_POLICY_ID,
      "result_sha256" => run_record.fetch("result_sha256")
    })
  end
  let(:research_result) { double(candidate_ready?: true, run_id: run_id, error_code: nil) }
  let(:workbench) { double("workbench") }
  let(:run_store) { double("run_store") }
  let(:selection) { double("selection") }

  around do |example|
    Dir.mktmpdir("episode-daily-cycle-") do |root|
      @cycle_store = EpisodeDailyCycleStore.new(storage_root: root)
      example.run
    end
  end

  def service
    described_class.new(
      cycle_store: @cycle_store,
      catalog_store: -> { { "snapshot_id" => "snapshot-123" } },
      workbench: workbench,
      run_store: run_store,
      selection: selection
    )
  end

  it "creates and records an automatically selected public-source candidate" do
    expect(workbench).to receive(:run).with(
      question: described_class::QUESTION,
      seed: Digest::SHA256.hexdigest("ramblin-aimblin-ai-8-ball-v1\0#{cycle_key}"),
      filters: {}, limit: 3,
      automation_policy_id: EpisodeAutomatedSourceReviewService::POLICY_ID
    ).and_return(research_result)
    expect(run_store).to receive(:recent).with(limit: 100).and_return([])
    expect(run_store).to receive(:read).with(run_id).and_return(run_record, selected_run)
    expect(selection).to receive(:select).with(run_id: run_id, expected_result_sha256: "c" * 64)
      .and_return(double(selected?: true, error_code: nil))

    result = service.run(cycle_key: cycle_key, trigger: "manual", now: now)

    expect(result).to have_attributes(status: "candidate_ready", research_run_id: run_id, error_code: nil)
    cycle = @cycle_store.read(cycle_key)
    expect(cycle.fetch("status")).to eq("candidate_ready")
    evidence = cycle.fetch("events").last.fetch("evidence")
    expect(evidence).to include("research_run_id" => run_id, "draw_id" => run_record.fetch("draw_id"),
      "snapshot_id" => "snapshot-123", "source_ids" => ["src-public-1"], "sha256" => "c" * 64)
    expect(JSON.generate(cycle)).not_to include("question", "source text", "private context")
  end

  it "resumes an abandoned research checkpoint from its deterministic run without another model call" do
    @cycle_store.claim(cycle_key: cycle_key, trigger: "manual", now: now)
    @cycle_store.advance(cycle_key: cycle_key, status: "researching", now: now + 1.minute)
    seed = Digest::SHA256.hexdigest("ramblin-aimblin-ai-8-ball-v1\0#{cycle_key}")
    existing = selected_run.merge(
      "seed" => seed,
      "question_sha256" => Digest::SHA256.hexdigest(described_class::QUESTION.b)
    )
    expect(run_store).to receive(:recent).with(limit: 100).and_return([existing])
    expect(run_store).to receive(:read).with(run_id).and_return(selected_run)
    expect(workbench).not_to receive(:run)
    expect(selection).not_to receive(:select)

    result = service.run(cycle_key: cycle_key, trigger: "manual", now: now + 32.minutes)

    expect(result).to have_attributes(status: "candidate_ready", research_run_id: run_id)
    expect(@cycle_store.read(cycle_key).fetch("attempts")).to eq(2)
  end

  it "records a quiet hold when local research returns no candidate" do
    no_candidate = double(candidate_ready?: false, run_id: nil, error_code: "no_interesting_angle")
    allow(workbench).to receive(:run).and_return(no_candidate)
    allow(run_store).to receive(:recent).and_return([])

    result = service.run(cycle_key: cycle_key, trigger: "manual", now: now)

    expect(result).to have_attributes(status: "held", error_code: "no_interesting_angle")
    expect(@cycle_store.read(cycle_key).fetch("status")).to eq("held")
  end
end
