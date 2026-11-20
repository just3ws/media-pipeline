# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "tempfile"
require "time"
require_relative "episode_source_content_store"

class EpisodeResearchRunStore
  STORAGE_ROOT = File.expand_path("../../storage/episode-research-runs", __dir__)
  MAX_RUN_BYTES = 1_000_000
  RUN_ID = /\Aepisode-run-[a-f0-9]{32}\z/
  AUTOMATED_SELECTION_POLICY_ID = "ramblin-aimblin-development-selection-v1"

  def initialize(storage_root: STORAGE_ROOT)
    @storage_root = File.expand_path(storage_root)
  end

  def write(record)
    return false unless valid_record?(record)

    with_lock(File::LOCK_EX) { write_unlocked(record) }
  rescue SystemCallError, JSON::GeneratorError
    false
  end

  def read(run_id)
    return nil unless valid_run_id?(run_id)

    with_lock(File::LOCK_SH) do
      path = run_path(run_id)
      return nil unless File.exist?(path)
      raise "research_run_invalid" if File.symlink?(path)

      record = JSON.parse(File.read(path))
      raise "research_run_invalid" unless valid_record?(record) && record["run_id"] == run_id

      record
    end
  rescue JSON::ParserError, KeyError
    raise "research_run_invalid"
  end

  def recent(limit: 20)
    return [] unless limit.is_a?(Integer) && limit.between?(1, 100)

    with_lock(File::LOCK_SH) do
      paths = Dir.glob(File.join(@storage_root, "episode-run-*.json"))
      paths.filter_map do |path|
        next if File.symlink?(path)

        record = JSON.parse(File.read(path))
        record if valid_record?(record)
      rescue JSON::ParserError, SystemCallError
        nil
      end.sort_by { |record| record.fetch("created_at") }.reverse.first(limit)
    end
  rescue SystemCallError
    []
  end

  def review(run_id:, expected_result_sha256:, decision:, reviewed_at: Time.now.utc)
    return false unless valid_run_id?(run_id) && %w[develop hold].include?(decision)

    with_lock(File::LOCK_EX) do
      path = run_path(run_id)
      return false unless File.file?(path) && !File.symlink?(path)

      record = JSON.parse(File.read(path))
      return false unless valid_record?(record) && record["run_id"] == run_id
      return false unless record["result_sha256"] == expected_result_sha256
      return false unless record["review"].nil?

      record["review"] = {
        "status" => decision == "develop" ? "selected_for_fact_check" : "held",
        "reviewed_by" => "local_operator",
        "reviewer_kind" => "human",
        "reviewed_at" => reviewed_at.utc.iso8601,
        "result_sha256" => expected_result_sha256,
        "hold_code" => decision == "hold" ? "sensitive_context" : nil
      }.compact
      if decision == "hold"
        record["question"] = nil
        record["draft"] = nil
      end
      write_unlocked(record)
    end
  rescue JSON::ParserError, KeyError, SystemCallError
    false
  end

  def automated_select_for_fact_check(run_id:, expected_result_sha256:, policy_id:, reviewed_at: Time.now.utc)
    return false unless valid_run_id?(run_id) && policy_id == AUTOMATED_SELECTION_POLICY_ID

    with_lock(File::LOCK_EX) do
      path = run_path(run_id)
      return false unless File.file?(path) && !File.symlink?(path)

      record = JSON.parse(File.read(path))
      return false unless valid_record?(record) && record["run_id"] == run_id
      return false unless record["result_sha256"] == expected_result_sha256 && record["review"].nil?
      return false unless automated_candidate_ready?(record)

      record["review"] = {
        "status" => "selected_for_fact_check",
        "reviewed_by" => "ramblin_aimblin_candidate_triage",
        "reviewer_kind" => "automated",
        "reviewed_at" => reviewed_at.utc.iso8601,
        "result_sha256" => expected_result_sha256,
        "policy_id" => policy_id,
        "provider" => "deterministic_policy",
        "model" => "episode-candidate-triage-v1"
      }
      write_unlocked(record)
    end
  rescue JSON::ParserError, KeyError, SystemCallError
    false
  end

  private

  def valid_run_id?(run_id)
    run_id.is_a?(String) && run_id.match?(RUN_ID)
  end

  def run_path(run_id)
    raise "invalid_run_id" unless valid_run_id?(run_id)

    File.join(@storage_root, "#{run_id}.json")
  end

  def with_lock(mode)
    raise "research_run_store_invalid" if File.symlink?(@storage_root)

    FileUtils.mkdir_p(@storage_root, mode: 0o700)
    File.chmod(0o700, @storage_root)
    lock_path = File.join(@storage_root, ".lock")
    raise "research_run_store_invalid" if File.symlink?(lock_path)

    File.open(lock_path, File::RDWR | File::CREAT, 0o600) do |lock|
      lock.chmod(0o600)
      lock.flock(mode)
      yield
    end
  end

  def write_unlocked(record)
    return false unless valid_record?(record)

    path = run_path(record.fetch("run_id"))
    Tempfile.create(["episode-research-run", ".json"], @storage_root) do |temporary|
      temporary.chmod(0o600)
      temporary.write(JSON.pretty_generate(record))
      temporary.write("\n")
      temporary.flush
      temporary.fsync
      File.rename(temporary.path, path)
    end
    File.chmod(0o600, path)
    true
  end

  def valid_record?(record)
    return false unless record.is_a?(Hash)
    legacy_keys = %w[schema_version run_id status catalog_snapshot_id draw_id seed filters limit selected_source_ids alternate_source_ids question question_sha256 draft result_sha256 provider model created_at review]
    keys = legacy_keys + ["source_review_policy_id"]
    return false unless [legacy_keys.sort, keys.sort].include?(record.keys.sort)
    return false unless record["schema_version"] == "1.0" && valid_run_id?(record["run_id"])
    return false unless record["status"] == "draft_requires_human_review"
    return false if record["source_review_policy_id"] &&
      record["source_review_policy_id"] != EpisodeSourceContentStore::AUTOMATED_REVIEW_POLICY_ID
    return false unless [record["catalog_snapshot_id"], record["draw_id"], record["seed"]].all? { |value| value.is_a?(String) && !value.empty? }
    return false unless record["filters"].is_a?(Hash) && record["limit"].is_a?(Integer) && record["limit"].between?(1, 12)
    return false unless record["selected_source_ids"].is_a?(Array) && record["selected_source_ids"].any?
    return false unless (record["selected_source_ids"] + Array(record["alternate_source_ids"])).all? { |id| id.is_a?(String) && id.match?(/\A[A-Za-z0-9][A-Za-z0-9._:-]{2,127}\z/) }
    return false unless record["question_sha256"].is_a?(String) && record["question_sha256"].match?(/\A[a-f0-9]{64}\z/)
    return false unless record["result_sha256"].is_a?(String) && record["result_sha256"].match?(/\A[a-f0-9]{64}\z/)
    return false unless %w[loopback_local agy_cli].include?(record["provider"])
    return false unless record["model"].is_a?(String) && record["model"].match?(%r{\A[A-Za-z0-9._:/-]{1,160}\z})
    return false unless valid_question_and_draft?(record)
    return false unless record["review"].nil? || valid_review?(record["review"], record["result_sha256"])

    JSON.generate(record).bytesize <= MAX_RUN_BYTES
  rescue JSON::GeneratorError
    false
  end

  def valid_question_and_draft?(record)
    if record["draft"].is_a?(Hash)
      return false unless record["question"].is_a?(String) && record["question"].bytesize.between?(1, 10_000)
      return false unless Digest::SHA256.hexdigest(record["question"].b) == record["question_sha256"]
      return false unless Digest::SHA256.hexdigest(JSON.generate(record["draft"])) == record["result_sha256"]
      return false unless record["review"].nil? || record.dig("review", "status") == "selected_for_fact_check"

      true
    elsif record["draft"].nil?
      record["question"].nil? && record["review"].is_a?(Hash) && record.dig("review", "status") == "held"
    else
      false
    end
  end

  def valid_review?(review, result_sha256)
    return false unless review.is_a?(Hash) && review["reviewed_at"].is_a?(String) &&
      review["result_sha256"] == result_sha256

    if review["reviewer_kind"] == "human"
      return false unless review["reviewed_by"] == "local_operator" && %w[selected_for_fact_check held].include?(review["status"])

      return review["status"] == "held" ? review["hold_code"] == "sensitive_context" : !review.key?("hold_code")
    end

    review["reviewer_kind"] == "automated" && review["status"] == "selected_for_fact_check" &&
      review["reviewed_by"] == "ramblin_aimblin_candidate_triage" &&
      review["policy_id"] == AUTOMATED_SELECTION_POLICY_ID && review["provider"] == "deterministic_policy" &&
      review["model"] == "episode-candidate-triage-v1" && !review.key?("hold_code")
  end

  def automated_candidate_ready?(record)
    return false unless record["status"] == "draft_requires_human_review" && record["source_review_policy_id"] == EpisodeSourceContentStore::AUTOMATED_REVIEW_POLICY_ID
    return false unless record["question"].is_a?(String) && record["draft"].is_a?(Hash)

    draft = record.fetch("draft")
    angles = draft["episode_angles"]
    points = draft["supported_points"]
    return false unless angles.is_a?(Array) && angles.any? && points.is_a?(Array) && points.any?

    source_ids = record.fetch("selected_source_ids")
    angle_ids = angles.flat_map { |angle| Array(angle["source_ids"]) }
    point_ids = points.flat_map { |point| Array(point["source_ids"]) }
    (angle_ids + point_ids).all? { |id| source_ids.include?(id) }
  end
end
