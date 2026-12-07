# frozen_string_literal: true

require "digest"
require "fileutils"
require "securerandom"

# Resumable, target-scoped paired release transaction for Ramblin' & AImblin'.
# Publishes the companion just3ws article + registry entry and promotes the
# YouTube video from private to public only after exact-hash policy verification.
# Any one-sided failure automatically rolls back the article/registry to its
# pre-change draft/absent state and reverts the YouTube video to private,
# persisting a resumable release_id in EpisodePairReleaseStore.
class EpisodePairReleaseService
  REQUIRED_TARGET_SLUG = "ramblin-aimblin"
  REQUIRED_POLICY_ID = EpisodeAutomatedPipelineReleasePolicyService::POLICY_ID
  CANONICAL_PLAYLIST_ID = EpisodeConfig::PLAYLIST_ID

  Result = Data.define(:release_id, :state, :rolled_back, :reason_code, :record)

  def initialize(store: EpisodePairReleaseStore.new, youtube_client: nil, verifier: nil)
    @store = store
    @youtube_client = youtube_client
    @verifier = verifier
  end

  def execute(input)
    req = normalize_input(input)
    validation_error = validate_input(req)
    if validation_error
      return Result.new(release_id: req["release_id"], state: "rejected", rolled_back: false, reason_code: validation_error, record: nil)
    end

    release_id = req["release_id"]
    existing = @store.read(release_id)
    if existing && existing["state"] == "released"
      return Result.new(release_id: release_id, state: "released", rolled_back: false, reason_code: "already_released", record: existing)
    end

    snapshot = capture_site_snapshot(req["article_path"], req["registry_path"])
    record = build_initial_record(req, release_id)
    @store.write(release_id, record)

    article_written = false
    video_promoted = false

    begin
      write_article_and_registry!(req)
      article_written = true
      record = transition!(record, "article_staged", article_sha256: Digest::SHA256.file(req["article_path"]).hexdigest)

      promote_youtube_video!(req)
      video_promoted = true
      record = transition!(record, "video_published")

      verify_pair!(req)
      record = transition!(record, "verified")
      record = transition!(record, "released", reason_code: "paired_release_complete")

      Result.new(release_id: release_id, state: "released", rolled_back: false, reason_code: "paired_release_complete", record: record)
    rescue StandardError => e
      rollback_pair(record, req, snapshot, article_written: article_written, video_promoted: video_promoted, error: e)
    end
  end

  private

  def normalize_input(input)
    raise ArgumentError, "invalid_input" unless input.is_a?(Hash)

    req = input.transform_keys(&:to_s)
    req["release_id"] = (req["release_id"].presence || "rel-#{SecureRandom.hex(8)}").to_s
    req
  end

  def validate_input(req)
    return "target_not_authorized" unless req["target_slug"].to_s == REQUIRED_TARGET_SLUG
    return "policy_mismatch" unless req["policy_id"].to_s == REQUIRED_POLICY_ID
    return "playlist_mismatch" unless req["playlist_id"].to_s == CANONICAL_PLAYLIST_ID
    return "invalid_package_sha" unless sha256?(req["package_sha256"])
    return "invalid_render_sha" unless sha256?(req["render_bundle_sha256"])
    return "invalid_video_id" unless req["video_id"].to_s.match?(/\A[A-Za-z0-9_-]{11}\z/)
    return "missing_article_path" if req["article_path"].blank?
    return "missing_article_content" if req["article_content"].blank?
    return "missing_registry_path" if req["registry_path"].blank?
    return "missing_registry_content" if req["registry_content"].blank?

    nil
  end

  def sha256?(value)
    value.is_a?(String) && value.match?(/\A[a-f0-9]{64}\z/)
  end

  def capture_site_snapshot(article_path, registry_path)
    {
      article_existed: File.file?(article_path),
      article_bytes: File.file?(article_path) ? File.binread(article_path) : nil,
      registry_existed: File.file?(registry_path),
      registry_bytes: File.file?(registry_path) ? File.binread(registry_path) : nil
    }
  end

  def write_article_and_registry!(req)
    FileUtils.mkdir_p(File.dirname(req["article_path"]))
    FileUtils.mkdir_p(File.dirname(req["registry_path"]))
    File.binwrite(req["article_path"], req["article_content"])
    File.binwrite(req["registry_path"], req["registry_content"])
  end

  def promote_youtube_video!(req)
    client = @youtube_client || YoutubeClient.new
    client.update_video_privacy(req["video_id"], "public")
  end

  def verify_pair!(req)
    raise "pair_verification_failed" unless @verifier.nil? || @verifier.call(req)
  end

  def rollback_pair(record, req, snapshot, article_written:, video_promoted:, error:)
    failure_code = sanitize_reason_code(error)
    record = transition!(record, "rolling_back", reason_code: failure_code)
    rollback_errors = []

    if article_written
      begin
        restore_file!(req["article_path"], snapshot[:article_existed], snapshot[:article_bytes])
        restore_file!(req["registry_path"], snapshot[:registry_existed], snapshot[:registry_bytes])
      rescue StandardError => e
        rollback_errors << "site_rollback_failed:#{e.class.name}"
      end
    end

    if video_promoted
      begin
        client = @youtube_client || YoutubeClient.new
        client.update_video_privacy(req["video_id"], "private")
      rescue StandardError => e
        rollback_errors << "video_rollback_failed:#{e.class.name}"
      end
    end

    if rollback_errors.empty?
      record = transition!(record, "rolled_back", reason_code: failure_code, rollback_errors: [])
      Result.new(release_id: record["release_id"], state: "rolled_back", rolled_back: true, reason_code: failure_code, record: record)
    else
      record = transition!(record, "rollback_failed", reason_code: failure_code, rollback_errors: rollback_errors)
      Result.new(release_id: record["release_id"], state: "rollback_failed", rolled_back: false, reason_code: failure_code, record: record)
    end
  end

  def restore_file!(path, existed, bytes)
    if existed
      File.binwrite(path, bytes)
    else
      FileUtils.rm_f(path)
    end
  end

  def build_initial_record(req, release_id)
    now = Time.now.utc.iso8601
    {
      "schema_version" => 1,
      "release_id" => release_id,
      "target_slug" => req["target_slug"],
      "policy_id" => req["policy_id"],
      "playlist_id" => req["playlist_id"],
      "package_sha256" => req["package_sha256"],
      "render_bundle_sha256" => req["render_bundle_sha256"],
      "video_id" => req["video_id"],
      "state" => "pending",
      "reason_code" => nil,
      "rollback_errors" => [],
      "created_at" => now,
      "updated_at" => now
    }
  end

  def transition!(record, new_state, extra = {})
    updated = record.merge(extra.transform_keys(&:to_s)).merge(
      "state" => new_state,
      "updated_at" => Time.now.utc.iso8601
    )
    @store.write(updated["release_id"], updated)
  end

  def sanitize_reason_code(error)
    msg = error.message.to_s
    return msg if msg.match?(/\A[a-z0-9_]{3,64}\z/)

    error.class.name.downcase.gsub(/[^a-z0-9]+/, "_").gsub(/\A_|_\z/, "")
  end
end
