# frozen_string_literal: true

require "digest"
require "time"
require_relative "episode_daily_cycle_store"
require_relative "episode_research_run_store"
require_relative "episode_source_catalog_store"
require_relative "episode_workbench_service"
require_relative "episode_automated_research_selection_service"
require_relative "episode_automated_source_review_service"
require_relative "episode_source_pool_prewarm_service"

class EpisodeDailyResearchCycleService
  POLICY_ID = EpisodeAutomatedSourceReviewService::POLICY_ID
  QUESTION = <<~QUESTION.strip.freeze
    Across the selected public sources, find the most specific and surprising
    supported perspective for Ramblin' & AImblin'. Prefer vivid details,
    tensions, oddities, or unfinished ideas that have not been reduced to a
    generic summary. Separate source facts from interpretation, name what the
    evidence cannot establish, and return no angle if the material is dull,
    thin, or uncertain. Do not invent chronology, causation, adoption, impact,
    outcomes, people, speech, or visual assets.
  QUESTION

  Result = Data.define(:status, :cycle_key, :research_run_id, :error_code) do
    def candidate_ready? = status == "candidate_ready"
  end

  def initialize(
    cycle_store: EpisodeDailyCycleStore.new,
    catalog_store: EpisodeSourceCatalogStore,
    workbench: EpisodeWorkbenchService.new,
    run_store: EpisodeResearchRunStore.new,
    selection: EpisodeAutomatedResearchSelectionService.new,
    clock: -> { Time.now.utc }
  )
    @cycle_store, @catalog_store, @workbench = cycle_store, catalog_store, workbench
    @run_store, @selection, @clock = run_store, selection, clock
  end

  def run(cycle_key: nil, trigger: "manual", now: @clock.call)
    cycle_key ||= EpisodeDailyCycleStore.current_cycle_key(now)
    claim = @cycle_store.claim(cycle_key: cycle_key, trigger: trigger, now: now)
    return result(claim.status, cycle_key, claim.record&.dig("research_run_id"), claim.error_code) unless claim.claimed? || claim.status == "resumed"

    record = claim.record
    return existing_candidate(cycle_key, record) if record.fetch("status") == "candidate_ready"
    return hold(cycle_key, "cycle_stage_not_researchable") unless %w[claimed researching].include?(record.fetch("status"))

    if record.fetch("status") == "claimed"
      advanced = @cycle_store.advance(cycle_key: cycle_key, status: "researching", now: now)
      return result("held", cycle_key, nil, advanced.error_code) unless advanced.advanced?
    end

    research_run = find_existing_run(cycle_key)
    unless research_run
      EpisodeSourcePoolPrewarmService.new.prewarm if ENV["EPISODE_AUTO_PREWARM"].to_s.strip.downcase == "true"
      catalog = read_catalog
      return hold_cycle(cycle_key, "source_catalog_unavailable", now) unless catalog

      research = @workbench.run(
        question: QUESTION,
        seed: seed_for(cycle_key),
        filters: {},
        limit: 3,
        automation_policy_id: POLICY_ID
      )
      return hold_cycle(cycle_key, reason_code(research.error_code || "research_held"), now) unless research.candidate_ready?

      research_run = @run_store.read(research.run_id)
      return hold_cycle(cycle_key, "research_run_unavailable", now) unless research_run
      return hold_cycle(cycle_key, "catalog_snapshot_changed", now) unless research_run["catalog_snapshot_id"] == catalog["snapshot_id"]
    end

    selection = ensure_selected(research_run)
    return hold_cycle(cycle_key, selection.error_code || "candidate_selection_held", now) unless selection

    selected = @run_store.read(research_run.fetch("run_id"))
    return hold_cycle(cycle_key, "research_run_unavailable", now) unless selected
    return hold_cycle(cycle_key, "candidate_selection_not_confirmed", now) unless selected_for_fact_check?(selected)

    evidence = {
      "research_run_id" => selected.fetch("run_id"),
      "draw_id" => selected.fetch("draw_id"),
      "snapshot_id" => selected.fetch("catalog_snapshot_id"),
      "source_ids" => selected.fetch("selected_source_ids"),
      "sha256" => selected.fetch("result_sha256")
    }
    advanced = @cycle_store.advance(cycle_key: cycle_key, status: "candidate_ready", now: now, evidence: evidence)
    return result("held", cycle_key, selected.fetch("run_id"), advanced.error_code) unless advanced.advanced?

    result("candidate_ready", cycle_key, selected.fetch("run_id"), nil)
  rescue StandardError
    hold(cycle_key, "daily_research_cycle_failed")
  end

  private

  def read_catalog
    @catalog_store.respond_to?(:call) ? @catalog_store.call : @catalog_store.read
  end

  def seed_for(cycle_key)
    Digest::SHA256.hexdigest("ramblin-aimblin-ai-8-ball-v1\0#{cycle_key}")
  end

  def find_existing_run(cycle_key)
    expected_question = Digest::SHA256.hexdigest(QUESTION.b)
    @run_store.recent(limit: 100).find do |run|
      run["seed"] == seed_for(cycle_key) && run["question_sha256"] == expected_question
    end
  end

  def ensure_selected(run)
    return selected_result(run) if selected_for_fact_check?(run)

    @selection.select(run_id: run.fetch("run_id"), expected_result_sha256: run.fetch("result_sha256"))
  end

  def selected_result(run)
    EpisodeAutomatedResearchSelectionService::Result.new("selected_for_fact_check", nil)
  end

  def selected_for_fact_check?(run)
    review = run["review"]
    review.is_a?(Hash) && review["status"] == "selected_for_fact_check" &&
      review["reviewer_kind"] == "automated" &&
      review["policy_id"] == EpisodeResearchRunStore::AUTOMATED_SELECTION_POLICY_ID &&
      review["result_sha256"] == run["result_sha256"]
  end

  def existing_candidate(cycle_key, record)
    event = record.fetch("events").reverse.find { |item| item["status"] == "candidate_ready" }
    run_id = event&.dig("evidence", "research_run_id")
    run = run_id && @run_store.read(run_id)
    return hold(cycle_key, "candidate_checkpoint_unavailable") unless run && selected_for_fact_check?(run)

    result("candidate_ready", cycle_key, run_id, nil)
  end

  def hold_cycle(cycle_key, code, now)
    reason = reason_code(code)
    @cycle_store.advance(cycle_key: cycle_key, status: "held", now: now, reason_code: reason)
    hold(cycle_key, reason)
  end

  def reason_code(code)
    normalized = code.to_s.downcase.gsub(/[^a-z0-9_]/, "_").gsub(/\A_+|_+\z/, "")[0, 64]
    normalized.match?(/\A[a-z][a-z0-9_]*\z/) ? normalized : "research_cycle_held"
  end

  def result(status, cycle_key, run_id, error_code)
    Result.new(status, cycle_key, run_id, error_code)
  end

  def hold(cycle_key, error_code)
    result("held", cycle_key, nil, error_code)
  end
end
