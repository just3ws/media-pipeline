# frozen_string_literal: true

require "date"
require "fileutils"
require "json"
require "tempfile"
require "time"

class EpisodeDailyCycleStore
  STORAGE_ROOT = File.expand_path("../../storage/episode-daily-cycles", __dir__)
  TIMEZONE = "America/Chicago"
  MINIMUM_INTERVAL = (12 * 60 * 60) + (30 * 60)
  ACTIVE_LEASE = 30 * 60
  MAX_ATTEMPTS = 3
  SCHEDULE_HOUR = 8
  SCHEDULE_GRACE = 2 * 60 * 60
  CYCLE_KEY = /\A\d{4}-\d{2}-\d{2}(?:T\d{2})?\z/
  ID = /\A[A-Za-z0-9][A-Za-z0-9._:-]{2,127}\z/
  HASH = /\A[a-f0-9]{64}\z/
  REASON_CODE = /\A[a-z][a-z0-9_]{0,63}\z/

  STATUSES = %w[
    claimed researching candidate_ready packaging package_ready rendering rendered staged
    ingesting pair_verifying released held
  ].freeze
  TRANSITIONS = {
    "claimed" => %w[researching held],
    "researching" => %w[candidate_ready held],
    "candidate_ready" => %w[packaging held],
    "packaging" => %w[package_ready held],
    "package_ready" => %w[rendering held],
    "rendering" => %w[rendered held],
    "rendered" => %w[staged held],
    "staged" => %w[ingesting held],
    "ingesting" => %w[pair_verifying held],
    "pair_verifying" => %w[released held],
    "held" => [],
    "released" => []
  }.freeze
  EVIDENCE_FIELDS = %w[
    source_ids package_id bundle_id asset_id video_id article_slug sha256
    research_run_id draw_id snapshot_id
  ].freeze

  Result = Data.define(:status, :record, :error_code) do
    def claimed? = status == "claimed"
    def advanced? = status == "advanced"
  end

  def self.current_cycle_key(now = Time.now.utc, timezone: TIMEZONE)
    now.in_time_zone(timezone).strftime("%Y-%m-%dT%H")
  end

  def initialize(storage_root: STORAGE_ROOT, timezone: TIMEZONE)
    @storage_root = File.expand_path(storage_root)
    @timezone = timezone
  end

  def claim(cycle_key:, trigger:, now: Time.now.utc)
    return held("invalid_cycle_key") unless valid_cycle_key?(cycle_key)
    return held("invalid_trigger") unless %w[scheduled manual].include?(trigger)

    zoned_now = now.in_time_zone(@timezone)
    return held("cycle_key_not_current") unless cycle_key_matches_now?(cycle_key, zoned_now)
    return held("missed_cycle_window") if trigger == "scheduled" && !slot_cycle_key?(cycle_key) && !within_schedule_window?(zoned_now)

    with_lock do
      path = cycle_path(cycle_key)
      if File.exist?(path)
        record = read_unlocked(path)
        return Result.new("already_claimed", record, "cycle_already_claimed") if %w[released held].include?(record.fetch("status"))

        last_update = Time.iso8601(record.fetch("updated_at"))
        return Result.new("in_progress", record, "cycle_in_progress") if now.to_f - last_update.to_f < ACTIVE_LEASE
        return held("cycle_attempt_limit", record) if record.fetch("attempts") >= MAX_ATTEMPTS

        resumed = record.merge("attempts" => record.fetch("attempts") + 1, "updated_at" => now.utc.iso8601,
          "events" => record.fetch("events") + [{ "action" => "resumed", "at" => now.utc.iso8601 }])
        write_unlocked(path, resumed)
        return Result.new("resumed", resumed, nil)
      end

      latest = latest_record_unlocked
      if latest && trigger == "scheduled"
        previous_started_at = Time.iso8601(latest.fetch("started_at"))
        return held("minimum_interval_not_elapsed", latest) if now.to_f - previous_started_at.to_f < MINIMUM_INTERVAL
      end

      record = {
        "schema_version" => "1.0",
        "cycle_key" => cycle_key,
        "trigger" => trigger,
        "policy_id" => "ramblin-aimblin-daily-cycle-v1",
        "status" => "claimed",
        "started_at" => now.utc.iso8601,
        "updated_at" => now.utc.iso8601,
        "attempts" => 1,
        "events" => [{ "status" => "claimed", "at" => now.utc.iso8601 }]
      }
      write_unlocked(path, record)
      Result.new("claimed", record, nil)
    end
  rescue Date::Error, JSON::ParserError, KeyError, SystemCallError, TypeError
    held("cycle_store_unavailable")
  end

  def advance(cycle_key:, status:, now: Time.now.utc, reason_code: nil, evidence: {})
    return held("invalid_cycle_key") unless valid_cycle_key?(cycle_key)
    return held("invalid_cycle_status") unless STATUSES.include?(status)
    return held("invalid_reason_code") if reason_code && !reason_code.to_s.match?(REASON_CODE)
    return held("invalid_cycle_evidence") unless valid_evidence?(evidence)

    with_lock do
      path = cycle_path(cycle_key)
      return held("cycle_not_found") unless File.file?(path) && !File.symlink?(path)

      record = read_unlocked(path)
      current = record.fetch("status")
      return held("invalid_cycle_transition", record) unless TRANSITIONS.fetch(current, []).include?(status)
      return held("cycle_event_limit", record) if record.fetch("events").length >= 50

      event = { "status" => status, "at" => now.utc.iso8601 }
      event["reason_code"] = reason_code if reason_code
      event["evidence"] = evidence unless evidence.empty?
      updated = record.merge("status" => status, "updated_at" => now.utc.iso8601,
        "events" => record.fetch("events") + [event])
      write_unlocked(path, updated)
      Result.new("advanced", updated, nil)
    end
  rescue JSON::ParserError, KeyError, SystemCallError, TypeError
    held("cycle_store_unavailable")
  end

  def read(cycle_key)
    return unless valid_cycle_key?(cycle_key)

    with_lock do
      path = cycle_path(cycle_key)
      return unless File.file?(path) && !File.symlink?(path)

      read_unlocked(path)
    end
  rescue JSON::ParserError, KeyError, SystemCallError
    nil
  end

  private

  def valid_cycle_key?(cycle_key)
    return false unless cycle_key.is_a?(String) && cycle_key.match?(CYCLE_KEY)

    date_part, hour_part = cycle_key.split("T", 2)
    return false unless Date.iso8601(date_part).iso8601 == date_part

    hour_part.nil? || hour_part.to_i.between?(0, 23)
  rescue Date::Error
    false
  end

  def slot_cycle_key?(cycle_key)
    cycle_key.include?("T")
  end

  def cycle_key_matches_now?(cycle_key, zoned_now)
    if slot_cycle_key?(cycle_key)
      cycle_key == zoned_now.strftime("%Y-%m-%dT%H")
    else
      cycle_key == zoned_now.to_date.iso8601
    end
  end

  def within_schedule_window?(zoned_now)
    scheduled_at = zoned_now.change(hour: SCHEDULE_HOUR, min: 0, sec: 0)
    zoned_now >= scheduled_at && zoned_now <= scheduled_at + SCHEDULE_GRACE
  end

  def valid_evidence?(evidence)
    return false unless evidence.is_a?(Hash) && (evidence.keys - EVIDENCE_FIELDS).empty?

    evidence.all? do |key, value|
      case key
      when "source_ids"
        value.is_a?(Array) && value.length <= 20 && value.all? { |item| item.is_a?(String) && item.match?(ID) }
      when "sha256"
        value.is_a?(String) && value.match?(HASH)
      when "article_slug"
        value.is_a?(String) && value.match?(/\A[a-z0-9]+(?:-[a-z0-9]+)*\z/)
      else
        value.is_a?(String) && value.match?(ID)
      end
    end
  end

  def with_lock
    FileUtils.mkdir_p(@storage_root, mode: 0o700)
    raise "cycle_store_root_symlink" if File.symlink?(@storage_root)

    File.chmod(0o700, @storage_root)
    lock_path = File.join(@storage_root, ".lock")
    raise "cycle_store_lock_symlink" if File.symlink?(lock_path)

    File.open(lock_path, File::RDWR | File::CREAT, 0o600) do |lock|
      lock.flock(File::LOCK_EX)
      yield
    ensure
      lock.flock(File::LOCK_UN)
    end
  end

  def cycle_path(cycle_key)
    File.join(@storage_root, "#{cycle_key}.json")
  end

  def latest_record_unlocked
    Dir.glob(File.join(@storage_root, "????-??-??*.json")).filter_map do |path|
      next if File.symlink?(path)

      record = read_unlocked(path)
      record if record["policy_id"] == "ramblin-aimblin-daily-cycle-v1"
    rescue JSON::ParserError, KeyError, SystemCallError
      raise "cycle_record_invalid"
    end.max_by { |record| Time.iso8601(record.fetch("started_at")) }
  end

  def read_unlocked(path)
    raise "cycle_record_symlink" if File.symlink?(path)

    record = JSON.parse(File.read(path))
    raise "cycle_record_invalid" unless valid_record?(record)

    record
  end

  def valid_record?(record)
    return false unless record.is_a?(Hash) && record.keys.sort == %w[
      attempts cycle_key events policy_id schema_version started_at status trigger updated_at
    ].sort
    return false unless record["schema_version"] == "1.0" &&
      record["policy_id"] == "ramblin-aimblin-daily-cycle-v1" && STATUSES.include?(record["status"])
    return false unless valid_cycle_key?(record["cycle_key"]) && %w[scheduled manual].include?(record["trigger"])
    return false unless record["attempts"].is_a?(Integer) && record["attempts"].between?(1, MAX_ATTEMPTS)
    return false unless record["events"].is_a?(Array) && record["events"].length.between?(1, 50)
    return false unless [record["started_at"], record["updated_at"]].all? { |value| Time.iso8601(value) }

    record["events"].all? do |event|
      event.is_a?(Hash) && (event.keys - %w[status action at reason_code evidence]).empty? &&
        Time.iso8601(event.fetch("at")) &&
        (!event.key?("status") || STATUSES.include?(event["status"])) &&
        (!event.key?("action") || event["action"] == "resumed") &&
        (!event.key?("reason_code") || event["reason_code"].to_s.match?(REASON_CODE)) &&
        (!event.key?("evidence") || valid_evidence?(event["evidence"]))
    end
  rescue ArgumentError, TypeError, KeyError
    false
  end

  def write_unlocked(path, record)
    Tempfile.create([".episode-cycle-", ".tmp"], @storage_root) do |temporary|
      temporary.chmod(0o600)
      temporary.write(JSON.generate(record))
      temporary.flush
      temporary.fsync
      File.rename(temporary.path, path)
      File.chmod(0o600, path)
    end
  end

  def held(code, record = nil)
    Result.new("held", record, code)
  end
end
