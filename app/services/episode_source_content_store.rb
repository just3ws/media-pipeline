# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "tempfile"
require "time"
require "uri"

class EpisodeSourceContentStore
  STORAGE_ROOT = File.expand_path("../../storage/episode-source-content", __dir__)
  MAX_CONTENT_BYTES = 1_000_000
  REVIEW_POLICY_IDS = %w[public-source-v1 tmi-audience-review-v1].freeze
  AUTOMATED_REVIEW_POLICY_ID = "ramblin-aimblin-source-review-v1"

  def initialize(storage_root: STORAGE_ROOT)
    @storage_root = File.expand_path(storage_root)
  end

  def read(source_id)
    with_lock(File::LOCK_SH) do
      path = record_path(source_id)
      return nil unless File.exist?(path)
      raise "content_record_invalid" if File.symlink?(path)

      record = JSON.parse(File.read(path))
      raise "content_record_invalid" unless valid_record?(record, source_id)

      record
    end
  rescue JSON::ParserError, KeyError
    raise "content_record_invalid"
  end

  def write(source:, text:, content_sha256:, fetched_at:)
    return false unless valid_source_id?(source["source_id"])
    return false unless text.is_a?(String) && text.bytesize.between?(1, MAX_CONTENT_BYTES)
    return false unless Digest::SHA256.hexdigest(text.b) == content_sha256

    record = {
      "schema_version" => 1,
      "source_id" => source.fetch("source_id"),
      "canonical_url" => source.fetch("canonical_url"),
      "content_revision" => source["content_revision"],
      "content_sha256" => content_sha256,
      "text" => text,
      "fetched_at" => fetched_at.utc.iso8601,
      "scan_status" => "no_patterns_detected",
      "review" => nil
    }
    with_lock(File::LOCK_EX) { write_unlocked(record) }
  rescue KeyError, SystemCallError
    false
  end

  def review(source_id:, expected_content_sha256:, decision:, hold_code: nil, reviewed_at: Time.now.utc)
    return false unless valid_source_id?(source_id)
    return false unless %w[clear hold].include?(decision)
    return false unless decision == "clear" ? hold_code.nil? : hold_code == "sensitive_context"

    with_lock(File::LOCK_EX) do
      path = record_path(source_id)
      return false unless File.file?(path) && !File.symlink?(path)

      record = JSON.parse(File.read(path))
      return false unless valid_record?(record, source_id)
      return false unless record.fetch("content_sha256") == expected_content_sha256

      status = decision == "clear" ? "clear" : "held"
      record["review"] = {
        "status" => status,
        "reviewer_kind" => "human",
        "reviewed_by" => "local_operator",
        "reviewed_at" => reviewed_at.utc.iso8601,
        "content_sha256" => expected_content_sha256,
        "policy_ids" => REVIEW_POLICY_IDS,
        "hold_code" => hold_code
      }.compact
      record["text"] = nil if status == "held"
      write_unlocked(record)
    end
  rescue JSON::ParserError, KeyError, SystemCallError
    false
  end

  def automated_review(source_id:, expected_content_sha256:, decision:, policy_id:, provider:, model:,
    finding_codes: [], reviewed_at: Time.now.utc)
    return false unless valid_source_id?(source_id) && %w[clear held].include?(decision)
    return false unless policy_id == AUTOMATED_REVIEW_POLICY_ID
    return false unless provider == "loopback_local" && model.is_a?(String) && !model.empty?
    return false unless finding_codes.is_a?(Array) && finding_codes.all? { |code| code.is_a?(String) && code.match?(/\A[a-z0-9_]{1,80}\z/) }
    return false if decision == "clear" && finding_codes != ["no_material_risk"]
    return false if decision == "held" && finding_codes.empty?

    with_lock(File::LOCK_EX) do
      path = record_path(source_id)
      return false unless File.file?(path) && !File.symlink?(path)

      record = JSON.parse(File.read(path))
      return false unless valid_record?(record, source_id)
      return false unless record.fetch("content_sha256") == expected_content_sha256

      record["review"] = {
        "status" => decision,
        "reviewer_kind" => "automated",
        "reviewed_by" => "episode_local_content_policy",
        "reviewed_at" => reviewed_at.utc.iso8601,
        "content_sha256" => expected_content_sha256,
        "policy_ids" => [policy_id],
        "provider" => provider,
        "model" => model,
        "finding_codes" => finding_codes
      }
      record["text"] = nil if decision == "held"
      write_unlocked(record)
    end
  rescue JSON::ParserError, KeyError, SystemCallError
    false
  end

  private

  def valid_source_id?(source_id)
    source_id.is_a?(String) && source_id.match?(/\Asource-[a-f0-9]{64}\z/)
  end

  def record_path(source_id)
    raise "invalid_source_id" unless valid_source_id?(source_id)

    File.join(@storage_root, "#{Digest::SHA256.hexdigest(source_id)}.json")
  end

  def with_lock(mode)
    raise "content_store_invalid" if File.symlink?(@storage_root)

    FileUtils.mkdir_p(@storage_root, mode: 0o700)
    File.chmod(0o700, @storage_root)
    lock_path = File.join(@storage_root, ".lock")
    raise "content_store_invalid" if File.symlink?(lock_path)

    File.open(lock_path, File::RDWR | File::CREAT, 0o600) do |lock|
      lock.chmod(0o600)
      lock.flock(mode)
      yield
    end
  end

  def write_unlocked(record)
    return false unless valid_record?(record, record["source_id"])

    path = record_path(record.fetch("source_id"))
    Tempfile.create(["episode-source-content", ".json"], @storage_root) do |temporary|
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

  def valid_record?(record, source_id)
    return false unless record.is_a?(Hash)
    return false unless record.keys.sort == %w[canonical_url content_revision content_sha256 fetched_at review scan_status schema_version source_id text].sort
    return false unless record["schema_version"] == 1 && record["source_id"] == source_id
    return false unless valid_canonical_url?(record["canonical_url"])
    return false unless record["content_sha256"].is_a?(String) && record["content_sha256"].match?(/\A[a-f0-9]{64}\z/)
    if record["text"].is_a?(String)
      return false unless record["text"].bytesize.between?(1, MAX_CONTENT_BYTES)
      return false unless Digest::SHA256.hexdigest(record["text"].b) == record["content_sha256"]
    elsif !record["text"].nil? || record.dig("review", "status") != "held"
      return false
    end
    return false unless record["scan_status"] == "no_patterns_detected"
    return false unless record["review"].nil? || valid_review?(record["review"], record["content_sha256"])

    true
  end

  def valid_review?(review, content_sha256)
    return false unless review.is_a?(Hash) && %w[clear held].include?(review["status"]) &&
      review["content_sha256"] == content_sha256 && review["reviewed_at"].is_a?(String)

    if review["reviewer_kind"] == "human"
      review["reviewed_by"] == "local_operator" && review["policy_ids"] == REVIEW_POLICY_IDS
    elsif review["reviewer_kind"] == "automated"
      review["reviewed_by"] == "episode_local_content_policy" &&
        review["policy_ids"] == [AUTOMATED_REVIEW_POLICY_ID] && review["provider"] == "loopback_local" &&
        review["model"].is_a?(String) && review["finding_codes"].is_a?(Array) &&
        (review["status"] == "clear" ? review["finding_codes"] == ["no_material_risk"] : review["finding_codes"].any?)
    else
      false
    end
  end

  def valid_canonical_url?(value)
    return false unless value.is_a?(String)

    uri = URI.parse(value)
    return true if uri.scheme == "https" && uri.host == "www.just3ws.com" && uri.port == 443 && uri.userinfo.nil? && uri.query.nil? && uri.fragment.nil?

    uri.scheme == "https" && uri.host == "github.com" && uri.port == 443 && uri.userinfo.nil? && uri.query.nil? &&
      uri.path.match?(%r{\A/just3ws/[A-Za-z0-9_.-]+/blob/[0-9a-f]{40}/[^/]+(?:/[^/]+)*\z}) &&
      uri.fragment.to_s.match?(/\AL[1-9][0-9]*-L[1-9][0-9]*\z/)
  rescue URI::InvalidURIError
    false
  end
end
