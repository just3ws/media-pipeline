# frozen_string_literal: true

require_relative "../services/episode_daily_cycle_store"
require_relative "../services/episode_daily_research_cycle_service"
require_relative "../services/episode_daily_package_cycle_service"
require_relative "../services/episode_daily_media_cycle_service"

class EpisodeDailyCycleJob < ApplicationJob
  queue_as :default

  Result = Data.define(:status, :cycle_key, :research_run_id, :package_id, :bundle_id, :filename, :article_url, :error_code)

  def perform(cycle_key = nil, trigger: "scheduled")
    now = Time.current
    cycle_key ||= now.in_time_zone(EpisodeDailyCycleStore::TIMEZONE).to_date.iso8601
    cycle = EpisodeDailyCycleStore.new
    record = cycle.read(cycle_key)

    if record.nil? || %w[claimed researching].include?(record["status"])
      research = EpisodeDailyResearchCycleService.new.run(cycle_key: cycle_key, trigger: trigger, now: now)
      return result(research.status, cycle_key, research_run_id: research.research_run_id,
        error_code: research.error_code) unless research.candidate_ready?
      record = cycle.read(cycle_key)
    end

    if %w[candidate_ready packaging].include?(record&.fetch("status", nil))
      package = EpisodeDailyPackageCycleService.new.run(cycle_key: cycle_key, now: now)
      return result(package.status, cycle_key, research_run_id: research_run_id(record),
        package_id: package.package_id, error_code: package.error_code) unless package.package_ready?
      record = cycle.read(cycle_key)
    end

    if %w[package_ready rendering rendered staged].include?(record&.fetch("status", nil))
      media = EpisodeDailyMediaCycleService.new.run(cycle_key: cycle_key, now: now)
      return result(media.status, cycle_key, research_run_id: research_run_id(record),
        package_id: package_id(record), bundle_id: media.bundle_id,
        filename: media.filename, article_url: media.article_url, error_code: media.error_code)
    end

    result(record&.fetch("status", "held") || "held", cycle_key,
      research_run_id: research_run_id(record), package_id: package_id(record), error_code: cycle_error(record))
  rescue StandardError => error
    Rails.logger.error("EpisodeDailyCycleJob failed: #{error.class} #{error.backtrace&.first}")
    result("held", cycle_key, error_code: "daily_cycle_job_failed")
  end

  private

  def research_run_id(record)
    event = record&.fetch("events", [])&.reverse&.find { |item| item["status"] == "candidate_ready" }
    event&.dig("evidence", "research_run_id")
  end

  def package_id(record)
    event = record&.fetch("events", [])&.reverse&.find { |item| item["status"] == "package_ready" }
    event&.dig("evidence", "package_id")
  end

  def cycle_error(record)
    event = record&.fetch("events", [])&.reverse&.find { |item| item["status"] == "held" }
    event&.fetch("reason_code", nil) || "cycle_not_ready"
  end

  def result(status, cycle_key, research_run_id: nil, package_id: nil, bundle_id: nil,
    filename: nil, article_url: nil, error_code: nil)
    Result.new(status, cycle_key, research_run_id, package_id, bundle_id, filename, article_url, error_code)
  end
end
