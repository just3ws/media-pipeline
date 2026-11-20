# frozen_string_literal: true

require_relative "episode_daily_cycle_store"
require_relative "episode_package_draft_service"
require_relative "episode_package_draft_store"
require_relative "episode_automated_package_selection_service"
require_relative "episode_automated_package_review_service"
require_relative "episode_research_run_store"

class EpisodeDailyPackageCycleService
  Result = Data.define(:status, :cycle_key, :package_id, :package_sha256, :error_code) do
    def package_ready? = status == "package_ready"
  end

  def initialize(
    cycle_store: EpisodeDailyCycleStore.new,
    run_store: EpisodeResearchRunStore.new,
    package_store: EpisodePackageDraftStore.new,
    draft_service: EpisodePackageDraftService.new,
    selection: EpisodeAutomatedPackageSelectionService.new,
    reviewer: EpisodeAutomatedPackageReviewService.new
  )
    @cycle_store, @run_store, @package_store = cycle_store, run_store, package_store
    @draft_service, @selection, @reviewer = draft_service, selection, reviewer
  end

  def run(cycle_key:, now: Time.now.utc)
    record = @cycle_store.read(cycle_key)
    return held(cycle_key, "research_cycle_unavailable") unless record
    return package_ready_from_record(cycle_key, record) if record["status"] == "package_ready"
    if record["status"] == "candidate_ready"
      checkpoint = @cycle_store.advance(cycle_key: cycle_key, status: "packaging", now: now)
      return held(cycle_key, checkpoint.error_code || "cycle_checkpoint_failed") unless checkpoint.advanced?
      record = checkpoint.record
    elsif record["status"] == "packaging"
      claim = @cycle_store.claim(cycle_key: cycle_key, trigger: "manual", now: now)
      return held(cycle_key, claim.error_code || claim.status) unless claim.status == "resumed"
      record = claim.record
    else
      return held(cycle_key, "research_candidate_not_ready")
    end

    run_id = candidate_run_id(record)
    research_run = @run_store.read(run_id)
    return hold_cycle(cycle_key, "research_candidate_unavailable", now) unless research_run &&
      research_run["review"].is_a?(Hash) && research_run.dig("review", "reviewer_kind") == "automated" &&
      research_run.dig("review", "status") == "selected_for_fact_check"

    package_record = existing_package(run_id)
    unless package_record
      built = @draft_service.build(run_id: run_id)
      return hold_cycle(cycle_key, safe_error(built.error_code), now) unless built.created?

      package_record = @package_store.read(built.package_id)
    end
    return hold_cycle(cycle_key, "episode_package_unavailable", now) unless package_record

    return hold_cycle(cycle_key, "package_selection_held", now) unless ensure_selected(package_record)

    selected = @package_store.read(package_record.fetch("package_id"))
    return hold_cycle(cycle_key, "episode_package_unavailable", now) unless selected
    expected_package_sha256 = selected.fetch("package_sha256")
    approved_package_sha256 = expected_package_sha256
    unless automated_approved?(selected)
      reviewed = @reviewer.approve_for_render(
        package_id: selected.fetch("package_id"), expected_package_sha256: expected_package_sha256
      )
      return hold_cycle(cycle_key, safe_error(reviewed.error_codes.first), now) unless reviewed.approved?
      return hold_cycle(cycle_key, "approved_package_identity_mismatch", now) unless reviewed.package_id == selected.fetch("package_id")

      approved_package_sha256 = reviewed.package_sha256
      selected = @package_store.read(reviewed.package_id)
    end

    approved = selected
    return hold_cycle(cycle_key, "approved_package_unavailable", now) unless approved &&
      approved["status"] == "approved_for_render" && approved["package_sha256"] == approved_package_sha256 &&
      approved.dig("review", "reviewer_kind") == "automated"

    advanced = @cycle_store.advance(
      cycle_key: cycle_key, status: "package_ready", now: now,
      evidence: { "research_run_id" => run_id, "package_id" => approved.fetch("package_id"),
        "sha256" => approved.fetch("package_sha256") }
    )
    return held(cycle_key, advanced.error_code || "cycle_checkpoint_failed") unless advanced.advanced?

    Result.new("package_ready", cycle_key, approved.fetch("package_id"), approved.fetch("package_sha256"), nil)
  rescue StandardError => error
    Rails.logger.error("EpisodeDailyPackageCycleService failed: #{error.class} #{error.backtrace&.first}")
    held(cycle_key, "daily_package_cycle_failed")
  end

  private

  def candidate_run_id(record)
    record.fetch("events").reverse.find { |event| event["status"] == "candidate_ready" }
      &.dig("evidence", "research_run_id")
  end

  def existing_package(run_id)
    @package_store.recent(limit: 100).find do |record|
      record.dig("package", "query", "research_run_id") == run_id
    end
  end

  def ensure_selected(record)
    return true if automated_approved?(record)
    return true if record["status"] == "selected_for_fact_check" &&
      record.dig("review", "reviewer_kind") == "automated" &&
      record.dig("review", "policy_id") == EpisodePackageDraftStore::AUTOMATED_SELECTION_POLICY_ID
    return false unless record["status"] == "candidate" && record["review"].nil?

    result = @selection.select(
      package_id: record.fetch("package_id"), expected_package_sha256: record.fetch("package_sha256")
    )
    result.respond_to?(:selected?) ? result.selected? : result == true
  end

  def automated_approved?(record)
    record["status"] == "approved_for_render" &&
      record.dig("review", "reviewer_kind") == "automated" &&
      record.dig("review", "policy_id") == EpisodePackageDraftStore::AUTOMATED_RELEASE_POLICY_ID &&
      record.dig("review", "package_sha256") == record["package_sha256"]
  end

  def package_ready_from_record(cycle_key, record)
    evidence = record.fetch("events").reverse.find { |event| event["status"] == "package_ready" }&.fetch("evidence", {})
    package_id = evidence["package_id"]
    package = package_id && @package_store.read(package_id)
    return held(cycle_key, "approved_package_unavailable") unless package &&
      package["status"] == "approved_for_render" && package["package_sha256"] == evidence["sha256"] &&
      package.dig("review", "reviewer_kind") == "automated"

    Result.new("package_ready", cycle_key, package_id, evidence.fetch("sha256"), nil)
  end

  def hold_cycle(cycle_key, code, now)
    reason = safe_error(code)
    @cycle_store.advance(cycle_key: cycle_key, status: "held", now: now, reason_code: reason)
    held(cycle_key, reason)
  end

  def safe_error(code)
    value = code.to_s.downcase.gsub(/[^a-z0-9_]/, "_").gsub(/\A_+|_+\z/, "")[0, 64]
    value.match?(/\A[a-z][a-z0-9_]*\z/) ? value : "package_review_held"
  end

  def held(cycle_key, error_code)
    Result.new("held", cycle_key, nil, nil, error_code)
  end
end
