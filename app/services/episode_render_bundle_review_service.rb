# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "tempfile"
require "time"
require_relative "episode_config"
require_relative "episode_render_bundle_service"
require_relative "episode_package_contract"

class EpisodeRenderBundleReviewService
  BUNDLE_ROOT = EpisodeRenderBundleService::OUTPUT_ROOT
  HOLD_ROOT = EpisodeConfig.storage_path(:render_holds)
  BUNDLE_ID = /\Arender-[a-f0-9]{24}\z/
  CHECKS = %w[
    claim_context audio_attribution caption_accuracy ai_disclosure tmi_privacy
    rights_consent storyboard_context frames_thumbnail metadata_location
  ].freeze
  AUTOMATED_POLICY_ID = "ramblin-aimblin-media-review-v1"
  HOLD_CODES = %w[sensitive_media rights_consent caption_accuracy source_context metadata technical other].freeze
  Result = Data.define(:status, :bundle_id, :review_sha256, :error_codes) do
    def clear? = status == "human_media_review_clear"
  end

  def initialize(
    bundle_root: BUNDLE_ROOT, hold_root: HOLD_ROOT,
    package_store: EpisodePackageDraftStore.new, catalog_store: EpisodeSourceCatalogStore,
    clock: -> { Time.now.utc }
  )
    @bundle_root = File.expand_path(bundle_root)
    @hold_root = File.expand_path(hold_root)
    @package_store = package_store
    @catalog_store = catalog_store
    @clock = clock
  end

  def review(bundle_id:, expected_bundle_sha256:, decision:, checklist:, hold_code: nil, confirmed: false)
    with_review_lock(File::LOCK_EX) do
      review_unlocked(
        bundle_id: bundle_id, expected_bundle_sha256: expected_bundle_sha256,
        decision: decision, checklist: checklist, hold_code: hold_code, confirmed: confirmed
      )
    end
  end

  def cleared?(bundle_id:, expected_bundle_sha256:)
    with_review_lock(File::LOCK_SH) do
      cleared_unlocked?(bundle_id: bundle_id, expected_bundle_sha256: expected_bundle_sha256)
    end
  rescue SystemCallError
    false
  end

  def verified_bundle(bundle_id:, expected_bundle_sha256:)
    with_review_lock(File::LOCK_SH) do
      return nil unless valid_bundle_id?(bundle_id) && valid_sha256?(expected_bundle_sha256)

      directory = File.join(@bundle_root, bundle_id)
      manifest = read_bundle(directory, expected_bundle_sha256)
      manifest && { "directory" => directory, "manifest" => manifest }
    end
  rescue SystemCallError
    nil
  end

  def record_automated_review(bundle_id:, expected_bundle_sha256:, checks:, evidence_sha256:, policy_id:)
    with_review_lock(File::LOCK_EX) do
      return held("invalid_bundle_id") unless valid_bundle_id?(bundle_id)
      return held("invalid_bundle_hash") unless valid_sha256?(expected_bundle_sha256)
      return held("automated_review_policy_mismatch") unless policy_id == AUTOMATED_POLICY_ID
      return held("automated_review_evidence_invalid") unless valid_sha256?(evidence_sha256)
      return held("automated_review_checks_failed") unless valid_checklist?(checks) && checks.values.all?

      directory = File.join(@bundle_root, bundle_id)
      manifest = read_bundle(directory, expected_bundle_sha256)
      return held("bundle_unavailable") unless manifest
      return held("bundle_already_reviewed") if File.exist?(File.join(directory, "review.json"))

      record = {
        "schema_version" => "1.0", "bundle_id" => bundle_id,
        "bundle_sha256" => expected_bundle_sha256, "status" => "automated_media_review_clear",
        "reviewer_id" => "ramblin_aimblin_media_policy", "reviewer_kind" => "automated",
        "policy_id" => policy_id, "evidence_sha256" => evidence_sha256,
        "output_hashes" => manifest.fetch("outputs"), "reviewed_at" => @clock.call.utc.iso8601,
        "checklist" => checks
      }
      path = File.join(directory, "review.json")
      write_private(path, JSON.pretty_generate(record) + "\n")
      result("automated_media_review_clear", bundle_id, Digest::SHA256.file(path).hexdigest)
    end
  rescue JSON::ParserError, KeyError, SystemCallError
    held("automated_render_review_failed")
  end

  private

  def review_unlocked(bundle_id:, expected_bundle_sha256:, decision:, checklist:, hold_code:, confirmed:)
    return held("review_confirmation_required") unless confirmed == true
    return held("invalid_bundle_id") unless valid_bundle_id?(bundle_id)
    return held("invalid_bundle_hash") unless valid_sha256?(expected_bundle_sha256)
    return held("invalid_review_decision") unless %w[clear hold].include?(decision)
    return held("invalid_review_checklist") unless valid_checklist?(checklist)
    return held("hold_code_required") if decision == "hold" && !HOLD_CODES.include?(hold_code)
    return held("hold_code_not_allowed") if decision == "clear" && !hold_code.nil?
    return held("review_checklist_incomplete") if decision == "clear" && !checklist.values.all?
    return held("hold_requires_open_check") if decision == "hold" && checklist.values.all?

    bundle_dir = File.join(@bundle_root, bundle_id)
    record = read_bundle(bundle_dir, expected_bundle_sha256)
    return held("bundle_unavailable") unless record
    return held("bundle_already_reviewed") if File.exist?(File.join(bundle_dir, "review.json"))

    review = {
      "schema_version" => "1.0", "bundle_id" => bundle_id,
      "bundle_sha256" => expected_bundle_sha256,
      "status" => decision == "clear" ? "human_media_review_clear" : "held",
      "reviewer_id" => "local_operator", "reviewer_kind" => "human",
      "reviewed_at" => @clock.call.utc.iso8601,
      "checklist" => checklist,
      "hold_code" => hold_code
    }.compact

    if decision == "hold"
      write_hold_record(bundle_id, bundle_dir, review)
      return result("held", bundle_id, Digest::SHA256.hexdigest(JSON.generate(review)))
    end

    path = File.join(bundle_dir, "review.json")
    write_private(path, JSON.pretty_generate(review) + "\n")
    result("human_media_review_clear", bundle_id, Digest::SHA256.file(path).hexdigest)
  rescue JSON::ParserError, KeyError, SystemCallError
    held("render_review_failed")
  end

  def cleared_unlocked?(bundle_id:, expected_bundle_sha256:)
    return false unless valid_bundle_id?(bundle_id) && valid_sha256?(expected_bundle_sha256)

    bundle_dir = File.join(@bundle_root, bundle_id)
    bundle = read_bundle(bundle_dir, expected_bundle_sha256)
    return false unless bundle

    path = File.join(bundle_dir, "review.json")
    return false unless File.file?(path) && !File.symlink?(path)

    review = JSON.parse(File.read(path))
    common = review["bundle_sha256"] == expected_bundle_sha256 &&
      valid_checklist?(review["checklist"]) && review["checklist"].values.all?
    human_clear = review["status"] == "human_media_review_clear" && review["reviewer_kind"] == "human"
    automated_clear = review["status"] == "automated_media_review_clear" &&
      review["reviewer_kind"] == "automated" && review["policy_id"] == AUTOMATED_POLICY_ID &&
      valid_sha256?(review["evidence_sha256"]) && review["output_hashes"] == bundle.fetch("outputs")
    common && (human_clear || automated_clear)
  rescue JSON::ParserError, SystemCallError
    false
  end

  def read_bundle(bundle_dir, expected_sha)
    return nil if File.symlink?(bundle_dir) || !File.directory?(bundle_dir)
    bundle_id = File.basename(bundle_dir)
    return nil if File.exist?(File.join(@hold_root, bundle_id))

    manifest_path = File.join(bundle_dir, "manifest.json")
    seal_path = File.join(bundle_dir, "bundle.sha256")
    return nil unless [manifest_path, seal_path].all? { |path| File.file?(path) && !File.symlink?(path) }

    manifest = JSON.parse(File.read(manifest_path))
    return nil unless manifest["status"] == "rendered_pending_media_review"
    return nil unless manifest.dig("media_review", "status") == "pending"
    return nil unless manifest["outputs"].is_a?(Hash) && manifest["outputs"].any?
    package_record = @package_store.read(manifest.fetch("episode_id"))
    return nil unless package_record && package_record["status"] == "approved_for_render" &&
      package_record["package_sha256"] == manifest["package_sha256"]
    automated_release = package_record.dig("review", "reviewer_kind") == "automated" &&
      package_record.dig("review", "policy_id") == "ramblin-aimblin-package-release-v1" &&
      package_record.dig("package", "series", "slug") == "ramblin-aimblin"
    validation = EpisodePackageContract.validate(
      package_record.fetch("package"), release_ready: true, source_catalog: @catalog_store.read,
      automated_release: automated_release
    )
    return nil unless validation.valid?

    manifest.fetch("outputs").each do |name, sha|
      return nil unless name.is_a?(String) && File.basename(name) == name && valid_sha256?(sha)
      path = File.join(bundle_dir, name)
      return nil unless File.file?(path) && !File.symlink?(path) && Digest::SHA256.file(path).hexdigest == sha
    end

    manifest_sha = Digest::SHA256.file(manifest_path).hexdigest
    calculated = Digest::SHA256.hexdigest(
      [*manifest.fetch("outputs").sort.map { |name, sha| "#{name}:#{sha}" }, "manifest:#{manifest_sha}"].join("\n")
    )
    seal = File.read(seal_path).strip
    return nil unless calculated == expected_sha && seal == "#{expected_sha}  manifest.json"

    manifest
  rescue JSON::ParserError, KeyError, SystemCallError
    nil
  end

  def valid_checklist?(checklist)
    checklist.is_a?(Hash) && checklist.keys.sort == CHECKS.sort && checklist.values.all? { |value| value == true || value == false }
  end

  def valid_bundle_id?(value)
    value.is_a?(String) && value.match?(BUNDLE_ID)
  end

  def valid_sha256?(value)
    value.is_a?(String) && value.match?(/\A[a-f0-9]{64}\z/)
  end

  def write_hold_record(bundle_id, bundle_dir, review)
    FileUtils.mkdir_p(@hold_root, mode: 0o700)
    raise "hold_root_symlink" if File.symlink?(@hold_root)

    File.chmod(0o700, @hold_root)
    hold_dir = File.join(@hold_root, bundle_id)
    raise "held_bundle_exists" if File.exist?(hold_dir)

    File.rename(bundle_dir, hold_dir)
    File.chmod(0o700, hold_dir)
    write_private(File.join(hold_dir, "review.json"), JSON.pretty_generate(review) + "\n")
    hold_dir
  end

  def write_private(path, content)
    FileUtils.mkdir_p(File.dirname(path), mode: 0o700)
    Tempfile.create(["episode-render-review", ".tmp"], File.dirname(path)) do |temporary|
      temporary.chmod(0o600)
      temporary.write(content)
      temporary.flush
      temporary.fsync
      File.rename(temporary.path, path)
    end
    File.chmod(0o600, path)
  end

  def with_review_lock(mode)
    FileUtils.mkdir_p(@bundle_root, mode: 0o700)
    raise "bundle_root_symlink" if File.symlink?(@bundle_root)
    File.chmod(0o700, @bundle_root)
    lock_path = File.join(@bundle_root, ".review.lock")
    File.open(lock_path, File::RDWR | File::CREAT, 0o600) do |lock|
      lock.chmod(0o600)
      lock.flock(mode)
      yield
    end
  end

  def held(error_code)
    result("held", nil, nil, [error_code])
  end

  def result(status, bundle_id, review_sha256, error_codes = [])
    Result.new(status: status, bundle_id: bundle_id, review_sha256: review_sha256, error_codes: error_codes.freeze)
  end
end
