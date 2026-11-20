# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "tempfile"
require "time"
require_relative "episode_package_contract"

class EpisodePackageDraftStore
  STORAGE_ROOT = File.expand_path("../../storage/episode-package-drafts", __dir__)
  PACKAGE_ID = /\Aepisode-[a-f0-9]{24}\z/
  MAX_RECORD_BYTES = EpisodePackageContract::MAX_PACKAGE_BYTES + 20_000
  AUTOMATED_SELECTION_POLICY_ID = "ramblin-aimblin-package-selection-v1"
  AUTOMATED_RELEASE_POLICY_ID = "ramblin-aimblin-package-release-v1"
  AUTOMATED_CLAIM_POLICY_ID = "ramblin-aimblin-verbatim-claims-v1"
  AUTOMATED_ARTIFACT_POLICY_ID = "ramblin-aimblin-artifact-review-v1"
  AUTOMATED_RIGHTS_POLICY_ID = "ramblin-aimblin-rights-v1"
  AUTOMATED_EDITORIAL_POLICY_ID = "ramblin-aimblin-editorial-v1"

  def initialize(storage_root: STORAGE_ROOT)
    @storage_root = File.expand_path(storage_root)
  end

  def write(package)
    return false unless valid_package?(package)
    return false unless package.dig("release", "status") == "candidate"

    record = {
      "schema_version" => "1.0",
      "package_id" => package.fetch("episode_id"),
      "status" => "candidate",
      "source_ids" => package.fetch("sources").map { |source| source.fetch("source_id") },
      "package_sha256" => package_digest(package),
      "package" => package,
      "review" => nil
    }
    with_lock(File::LOCK_EX) { write_unlocked(record) }
  rescue SystemCallError, JSON::GeneratorError
    false
  end

  def read(package_id)
    return nil unless valid_package_id?(package_id)

    with_lock(File::LOCK_SH) do
      path = record_path(package_id)
      return nil unless File.exist?(path)
      raise "episode_package_record_invalid" if File.symlink?(path)
      return nil unless File.file?(path) && File.size(path) <= MAX_RECORD_BYTES

      record = JSON.parse(File.read(path))
      raise "episode_package_record_invalid" unless valid_record?(record) && record["package_id"] == package_id

      record
    end
  rescue JSON::ParserError, KeyError
    raise "episode_package_record_invalid"
  end

  def recent(limit: 20)
    return [] unless limit.is_a?(Integer) && limit.between?(1, 100)

    with_lock(File::LOCK_SH) do
      Dir.glob(File.join(@storage_root, "episode-*.json")).filter_map do |path|
        next if File.symlink?(path)
        next unless File.file?(path) && File.size(path) <= MAX_RECORD_BYTES

        record = JSON.parse(File.read(path))
        record if valid_record?(record)
      rescue JSON::ParserError, SystemCallError
        nil
      end.sort_by { |record| record["package"]&.dig("provenance", "created_at").to_s }.reverse.first(limit)
    end
  rescue SystemCallError
    []
  end

  def review(package_id:, expected_package_sha256:, decision:, reviewed_at: Time.now.utc)
    return false unless valid_package_id?(package_id) && %w[develop hold].include?(decision)

    with_lock(File::LOCK_EX) do
      path = record_path(package_id)
      return false unless File.file?(path) && !File.symlink?(path)

      record = JSON.parse(File.read(path))
      return false unless valid_record?(record)
      return false unless record["status"] == "candidate" ||
        (decision == "hold" && %w[selected_for_fact_check approved_for_render].include?(record["status"]))
      return false unless record["package_sha256"] == expected_package_sha256

      record["status"] = decision == "develop" ? "selected_for_fact_check" : "held"
      record["review"] = {
        "status" => record["status"],
        "reviewed_by" => "local_operator",
        "reviewer_kind" => "human",
        "reviewed_at" => reviewed_at.utc.iso8601,
        "package_sha256" => expected_package_sha256,
        "hold_code" => decision == "hold" ? "sensitive_context" : nil
      }.compact
      record["package"] = nil if decision == "hold"
      write_unlocked(record)
    end
  rescue JSON::ParserError, KeyError, SystemCallError
    false
  end

  def automated_select_for_fact_check(package_id:, expected_package_sha256:, policy_id:, reviewed_at: Time.now.utc)
    return false unless valid_package_id?(package_id) && policy_id == AUTOMATED_SELECTION_POLICY_ID

    with_lock(File::LOCK_EX) do
      path = record_path(package_id)
      return false unless File.file?(path) && !File.symlink?(path)

      record = JSON.parse(File.read(path))
      return false unless valid_record?(record) && record["status"] == "candidate"
      return false unless record["package_sha256"] == expected_package_sha256 && record["review"].nil?
      return false unless record.dig("package", "release", "status") == "candidate"
      return false unless EpisodePackageContract.validate(record.fetch("package")).valid?

      record["status"] = "selected_for_fact_check"
      record["review"] = {
        "status" => "selected_for_fact_check",
        "reviewed_by" => "ramblin_aimblin_package_triage",
        "reviewer_kind" => "automated",
        "reviewed_at" => reviewed_at.utc.iso8601,
        "package_sha256" => expected_package_sha256,
        "policy_id" => policy_id,
        "provider" => "deterministic_policy",
        "model" => "episode-package-triage-v1"
      }
      write_unlocked(record)
    end
  rescue JSON::ParserError, KeyError, SystemCallError
    false
  end

  def approve_for_render(package_id:, expected_package_sha256:, source_catalog:, reviewed_at: Time.now.utc)
    return false unless valid_package_id?(package_id)

    with_lock(File::LOCK_EX) do
      path = record_path(package_id)
      return false unless File.file?(path) && !File.symlink?(path)

      record = JSON.parse(File.read(path))
      return false unless valid_record?(record) && record["status"] == "selected_for_fact_check"
      return false unless record["package_sha256"] == expected_package_sha256

      package = record.fetch("package")
      package["release"]["status"] = "approved"
      return false unless EpisodePackageContract.validate(
        package, release_ready: true, source_catalog: source_catalog
      ).valid?

      package_sha256 = package_digest(package)
      record["status"] = "approved_for_render"
      record["package_sha256"] = package_sha256
      record["package"] = package
      record["review"] = {
        "status" => "approved_for_render",
        "reviewed_by" => "local_operator",
        "reviewer_kind" => "human",
        "reviewed_at" => reviewed_at.utc.iso8601,
        "package_sha256" => package_sha256
      }
      write_unlocked(record)
    end
  rescue JSON::ParserError, KeyError, SystemCallError
    false
  end

  def automated_approve_for_render(
    package_id:, expected_package_sha256:, source_catalog:, claim_verification:, artifact_reviews:,
    models:, reviewed_at: Time.now.utc, policy_id: AUTOMATED_RELEASE_POLICY_ID
  )
    return false unless valid_package_id?(package_id) && policy_id == AUTOMATED_RELEASE_POLICY_ID
    return false unless claim_verification.is_a?(Hash) &&
      claim_verification["status"] == "automated_claim_evidence_clear" &&
      claim_verification["policy_id"] == AUTOMATED_CLAIM_POLICY_ID &&
      valid_sha256?(claim_verification["evidence_sha256"])
    return false unless models.is_a?(Array) && models.any? { |model| model.is_a?(String) && model.present? }

    with_lock(File::LOCK_EX) do
      path = record_path(package_id)
      return false unless File.file?(path) && !File.symlink?(path)

      record = JSON.parse(File.read(path))
      return false unless valid_record?(record) && record["status"] == "selected_for_fact_check"
      return false unless record["package_sha256"] == expected_package_sha256

      package = record.fetch("package")
      return false unless package.dig("series", "slug") == "ramblin-aimblin"
      factual_claim_ids = package.fetch("claims").reject { |claim| claim["kind"] == "interpretation" }
        .map { |claim| claim["claim_id"] }.sort
      return false unless claim_verification["verified_claim_ids"].sort == factual_claim_ids

      artifacts = package.fetch("artifacts").index_by { |artifact| artifact["kind"] }
      return false unless %w[article episode_script].all? do |kind|
        review = artifact_reviews.is_a?(Hash) ? artifact_reviews[kind] : nil
        artifact = artifacts[kind]
        review.is_a?(Hash) && review["status"] == "automated_artifact_review_clear" &&
          review["policy_id"] == AUTOMATED_ARTIFACT_POLICY_ID &&
          review["content_sha256"] == artifact&.fetch("sha256") &&
          review["model"].is_a?(String) && review["model"].present?
      end

      sources = package.fetch("sources").index_by { |source| source.fetch("source_id") }
      catalog_sources = Array(source_catalog && source_catalog["sources"]).index_by { |source| source["source_id"] }
      return false unless sources.all? do |source_id, source|
        entry = catalog_sources[source_id]
        entry && entry["eligibility"] == "approved" && entry["visibility"] == "public" &&
          entry["canonical_url"] == source["canonical_url"] &&
          %w[cleared not_applicable].include?(entry["rights"]) &&
          %w[confirmed not_applicable].include?(entry["consent"]) &&
          (!%w[interview public_video].include?(entry["kind"]) || entry["consent"] == "confirmed")
      end
      return false unless package.fetch("storyboard").all? do |beat|
        source = sources[beat["asset_source_id"]]
        beat["visual_treatment"] == "original_graphic" && beat["voice_clone"] == false &&
          beat["ai_depiction_of_real_person"] == false && beat["voice_treatment"] == "synthetic_narration" &&
          beat["speaker_label"].to_s.match?(/AI narrator.*distinct synthetic voice/i) &&
          source && %w[cleared not_applicable].include?(source["rights"]) &&
          %w[confirmed not_applicable].include?(source["consent"])
      end

      reviewed_at = reviewed_at.utc.iso8601
      package.fetch("claims").each do |claim|
        next if claim["kind"] == "interpretation"

        claim["verification"] = "verified"
        claim["verification_review"] = {
          "status" => "clear", "reviewer_id" => "ramblin_aimblin_claim_verifier",
          "reviewer_kind" => "automated", "reviewed_at" => reviewed_at,
          "policy_ids" => [AUTOMATED_CLAIM_POLICY_ID],
          "evidence_sha256" => claim_verification.fetch("evidence_sha256")
        }
      end
      package.fetch("artifacts").each do |artifact|
        next unless %w[article episode_script].include?(artifact["kind"])

        review = artifact_reviews.fetch(artifact.fetch("kind"))
        artifact["screen"] = {
          "status" => "clear", "reviewer_id" => "ramblin_aimblin_artifact_reviewer",
          "reviewer_kind" => "automated", "reviewed_at" => reviewed_at,
          "policy_ids" => [AUTOMATED_ARTIFACT_POLICY_ID], "content_sha256" => artifact.fetch("sha256")
        }
      end
      package["reviews"]["privacy"] = {
        "status" => "clear", "reviewer_id" => "ramblin_aimblin_artifact_reviewer",
        "reviewer_kind" => "automated", "reviewed_at" => reviewed_at,
        "policy_ids" => [AUTOMATED_ARTIFACT_POLICY_ID], "tmi_dispositions" => []
      }
      package["reviews"]["rights"] = {
        "status" => "clear", "reviewer_id" => "ramblin_aimblin_rights_policy",
        "reviewer_kind" => "automated", "reviewed_at" => reviewed_at,
        "policy_ids" => [AUTOMATED_RIGHTS_POLICY_ID]
      }
      package["reviews"]["editorial"] = {
        "status" => "approved", "reviewer_id" => "ramblin_aimblin_editorial_policy",
        "reviewer_kind" => "automated", "reviewed_at" => reviewed_at,
        "policy_ids" => [AUTOMATED_EDITORIAL_POLICY_ID]
      }
      package.fetch("storyboard").each do |beat|
        source = sources.fetch(beat.fetch("asset_source_id"))
        beat["rights"] = source.fetch("rights")
        beat["consent"] = source.fetch("consent")
        beat["source_context"] = "preserved"
      end
      package["release"]["status"] = "approved"
      validation = EpisodePackageContract.validate(
        package, release_ready: true, source_catalog: source_catalog, automated_release: true
      )
      return false unless validation.valid?

      package_sha256 = package_digest(package)
      artifact_sha256s = artifacts.slice("article", "episode_script").transform_values { |artifact| artifact.fetch("sha256") }
      source_sha256s = package.fetch("sources").to_h do |source|
        [source.fetch("source_id"), source.dig("source_screen", "content_sha256")]
      end
      record["status"] = "approved_for_render"
      record["package_sha256"] = package_sha256
      record["package"] = package
      record["review"] = {
        "status" => "approved_for_render", "reviewed_by" => "ramblin_aimblin_package_policy",
        "reviewer_kind" => "automated", "reviewed_at" => reviewed_at,
        "package_sha256" => package_sha256, "policy_id" => policy_id,
        "provider" => "deterministic_policy+loopback_local", "model" => models.uniq.sort.join(","),
        "evidence_sha256" => claim_verification.fetch("evidence_sha256"),
        "artifact_sha256s" => artifact_sha256s, "source_sha256s" => source_sha256s
      }
      write_unlocked(record)
    end
  rescue JSON::ParserError, KeyError, SystemCallError, NoMethodError
    false
  end

  def record_review(package_id:, expected_package_sha256:, review_type:, decision:, confirmed:, claim_id: nil, reviewed_at: Time.now.utc)
    return false unless valid_package_id?(package_id) && confirmed == true

    with_lock(File::LOCK_EX) do
      path = record_path(package_id)
      return false unless File.file?(path) && !File.symlink?(path)

      record = JSON.parse(File.read(path))
      return false unless valid_record?(record) && record["status"] == "selected_for_fact_check"
      return false unless record["package_sha256"] == expected_package_sha256
      return false unless valid_review_action?(review_type, decision, claim_id, record.fetch("package"))

      package = record.fetch("package")
      reviewer = {
        "reviewer_id" => "local_operator",
        "reviewer_kind" => "human",
        "reviewed_at" => reviewed_at.utc.iso8601
      }
      hold_code = apply_review(package, review_type, decision, claim_id, reviewer)
      if hold_code
        record["status"] = "held"
        record["package"] = nil
        record["review"] = reviewer.merge(
          "reviewed_by" => "local_operator", "status" => "held",
          "package_sha256" => record.fetch("package_sha256"), "hold_code" => hold_code
        )
        return write_unlocked(record)
      end

      return false unless EpisodePackageContract.validate(package).valid?

      package_sha256 = package_digest(package)
      record["package_sha256"] = package_sha256
      record["package"] = package
      record["review"] = reviewer.merge(
        "reviewed_by" => "local_operator", "status" => "selected_for_fact_check",
        "package_sha256" => package_sha256
      )
      write_unlocked(record)
    end
  rescue JSON::ParserError, KeyError, SystemCallError, NoMethodError
    false
  end

  def revise_artifacts(package_id:, expected_package_sha256:, article_content:, script_content:, article_screen:, script_screen:, claim_texts: nil)
    return false unless valid_package_id?(package_id)
    return false unless [article_content, script_content].all? { |content| content.is_a?(String) && !content.empty? }

    with_lock(File::LOCK_EX) do
      path = record_path(package_id)
      return false unless File.file?(path) && !File.symlink?(path)

      record = JSON.parse(File.read(path))
      return false unless valid_record?(record) && record["status"] == "selected_for_fact_check"
      return false unless record["package_sha256"] == expected_package_sha256

      package = record.fetch("package")
      artifact_contents = { "article" => article_content, "episode_script" => script_content }
      artifact_screens = { "article" => article_screen, "episode_script" => script_screen }
      if claim_texts
        factual_claim_ids = package.fetch("claims").reject { |claim| claim["kind"] == "interpretation" }.map { |claim| claim["claim_id"] }.sort
        return false unless claim_texts.is_a?(Hash) && claim_texts.keys.sort == factual_claim_ids &&
          claim_texts.values.all? { |text| text.is_a?(String) && text.present? && text.bytesize <= 3000 }
      end
      package.fetch("artifacts").each do |artifact|
        kind = artifact.fetch("kind")
        next unless artifact_contents.key?(kind)

        content = artifact_contents.fetch(kind)
        sha256 = Digest::SHA256.hexdigest(content.b)
        screen = artifact_screens.fetch(kind)
        return false unless screen.is_a?(Hash) && screen["status"] == "clear" &&
          screen["content_sha256"] == sha256 && screen["reviewer_kind"] == "local_rule"

        artifact["content"] = content
        artifact["sha256"] = sha256
        artifact["automated_screen"] = screen
        artifact["screen"] = {
          "status" => "pending", "reviewer_kind" => "human",
          "policy_ids" => ["tmi-audience-review-v1"], "content_sha256" => sha256
        }
      end

      return false unless %w[article episode_script].all? { |kind| package.fetch("artifacts").any? { |artifact| artifact["kind"] == kind } }

      package.fetch("claims").each do |claim|
        next if claim["kind"] == "interpretation"

        claim["text"] = claim_texts.fetch(claim.fetch("claim_id")) if claim_texts
        claim["verification"] = "unverified"
        claim.delete("verification_review")
      end
      package["reviews"]["privacy"] = {
        "status" => "pending", "reviewer_kind" => "human", "policy_ids" => ["tmi-audience-review-v1"], "tmi_dispositions" => []
      }
      package["reviews"]["rights"] = {
        "status" => "pending", "reviewer_kind" => "human", "policy_ids" => ["source-rights-review-v1"]
      }
      package["reviews"]["editorial"] = { "status" => "pending" }

      return false unless EpisodePackageContract.validate(package).valid?

      package_sha256 = package_digest(package)
      record["package_sha256"] = package_sha256
      record["package"] = package
      record["review"]["package_sha256"] = package_sha256
      write_unlocked(record)
    end
  rescue JSON::ParserError, KeyError, SystemCallError, NoMethodError
    false
  end

  private

  def valid_package_id?(package_id)
    package_id.is_a?(String) && package_id.match?(PACKAGE_ID)
  end

  def record_path(package_id)
    raise "invalid_package_id" unless valid_package_id?(package_id)

    File.join(@storage_root, "#{package_id}.json")
  end

  def package_digest(package)
    Digest::SHA256.hexdigest(JSON.generate(package))
  end

  def valid_package?(package)
    package.is_a?(Hash) && package["episode_id"].is_a?(String) &&
      package["release"].is_a?(Hash) &&
      %w[candidate approved].include?(package.dig("release", "status")) &&
      package.fetch("episode_id").match?(PACKAGE_ID) &&
      EpisodePackageContract.validate(package).valid?
  rescue KeyError
    false
  end

  def valid_record?(record)
    return false unless record.is_a?(Hash)
    return false unless record.keys.sort == %w[schema_version package_id status source_ids package_sha256 package review].sort
    return false unless record["schema_version"] == "1.0" && valid_package_id?(record["package_id"])
    return false unless record["package_sha256"].is_a?(String) && record["package_sha256"].match?(/\A[a-f0-9]{64}\z/)
    return false unless %w[candidate selected_for_fact_check approved_for_render held].include?(record["status"])
    return false unless record["source_ids"].is_a?(Array) && record["source_ids"].any?
    return false unless record["source_ids"].all? { |source_id| source_id.is_a?(String) && source_id.match?(/\A[A-Za-z0-9][A-Za-z0-9._:-]{2,127}\z/) }
    return false unless record["source_ids"].uniq.length == record["source_ids"].length

    if record["status"] == "held"
      record["package"].nil? && valid_review?(record["review"], "held", record["package_sha256"])
    else
      package = record["package"]
      valid_package?(package) && package["episode_id"] == record["package_id"] &&
        package.fetch("sources").map { |source| source.fetch("source_id") } == record["source_ids"] &&
        package_digest(package) == record["package_sha256"] &&
        case record["status"]
        when "candidate"
          record["review"].nil? && package.dig("release", "status") == "candidate"
        when "selected_for_fact_check"
          package.dig("release", "status") == "candidate" &&
            valid_review?(record["review"], "selected_for_fact_check", record["package_sha256"], package: package)
        when "approved_for_render"
          package.dig("release", "status") == "approved" &&
            valid_review?(record["review"], "approved_for_render", record["package_sha256"], package: package)
        else
          false
        end
    end
  end

  def valid_review?(review, status, package_sha256, package: nil)
    return false unless review.is_a?(Hash) && review["status"] == status &&
      review["reviewed_at"].is_a?(String) && review["package_sha256"] == package_sha256

    if review["reviewer_kind"] == "human"
      return false unless review["reviewed_by"] == "local_operator"

      return status == "held" ? %w[sensitive_context privacy_review_hold rights_review_hold editorial_rejected claim_verification_hold].include?(review["hold_code"]) : !review.key?("hold_code")
    end

    return status == "selected_for_fact_check" &&
      review["reviewed_by"] == "ramblin_aimblin_package_triage" &&
      review["policy_id"] == AUTOMATED_SELECTION_POLICY_ID &&
      review["provider"] == "deterministic_policy" && review["model"] == "episode-package-triage-v1" &&
      !review.key?("hold_code") if status == "selected_for_fact_check"

    status == "approved_for_render" && package&.dig("series", "slug") == "ramblin-aimblin" &&
      review["reviewed_by"] == "ramblin_aimblin_package_policy" &&
      review["policy_id"] == AUTOMATED_RELEASE_POLICY_ID &&
      review["provider"] == "deterministic_policy+loopback_local" &&
      valid_sha256?(review["evidence_sha256"]) &&
      review["artifact_sha256s"] == package.fetch("artifacts").select { |artifact| %w[article episode_script].include?(artifact["kind"]) }
        .index_by { |artifact| artifact["kind"] }.transform_values { |artifact| artifact["sha256"] } &&
      review["source_sha256s"] == package.fetch("sources").to_h { |source| [source["source_id"], source.dig("source_screen", "content_sha256")] }
  end

  def valid_sha256?(value)
    value.is_a?(String) && value.match?(/\A[a-f0-9]{64}\z/)
  end

  def apply_review(package, review_type, decision, claim_id, reviewer)
    case review_type
    when "claim"
      claim = package.fetch("claims").find { |candidate| candidate["claim_id"] == claim_id }
      return "claim_verification_hold" unless decision == "verified" && claim && claim["kind"] != "interpretation"

      claim["verification"] = "verified"
      claim["verification_review"] = reviewer.merge(
        "status" => "clear", "policy_ids" => ["human-claim-verification-v1"]
      )
    when "privacy"
      return "privacy_review_hold" if decision == "hold"
      return "privacy_review_hold" unless decision == "clear"

      package.dig("reviews", "privacy").merge!(
        reviewer.merge("status" => "clear", "policy_ids" => ["tmi-audience-review-v1"], "tmi_dispositions" => [])
      )
      package.fetch("artifacts").each do |artifact|
        artifact["screen"] = reviewer.merge(
          "status" => "clear", "policy_ids" => ["tmi-audience-review-v1"],
          "content_sha256" => artifact.fetch("sha256")
        )
      end
    when "rights"
      return "rights_review_hold" if decision == "hold"
      return "rights_review_hold" unless decision == "clear"
      return "rights_review_hold" unless package.fetch("sources").all? do |source|
        %w[cleared not_applicable].include?(source["rights"]) &&
          %w[confirmed not_applicable].include?(source["consent"])
      end

      package["reviews"]["rights"] = reviewer.merge(
        "status" => "clear", "policy_ids" => ["source-rights-review-v1"]
      )
      sources_by_id = package.fetch("sources").index_by { |source| source.fetch("source_id") }
      package.fetch("storyboard").each do |beat|
        source = sources_by_id.fetch(beat.fetch("asset_source_id"))
        beat["rights"] = source.fetch("rights")
        beat["consent"] = source.fetch("consent")
        beat["source_context"] = "preserved"
      end
    when "editorial"
      return "editorial_rejected" if decision == "rejected"
      return "editorial_rejected" unless decision == "approved"

      package["reviews"]["editorial"] = reviewer.merge("status" => "approved")
    else
      return "claim_verification_hold"
    end

    nil
  end

  def valid_review_action?(review_type, decision, claim_id, package)
    case review_type
    when "claim"
      %w[verified hold].include?(decision) &&
        package.fetch("claims").any? { |claim| claim["claim_id"] == claim_id && claim["kind"] != "interpretation" }
    when "privacy", "rights"
      return %w[clear hold].include?(decision) unless review_type == "rights" && decision == "clear"

      package.fetch("sources").all? do |source|
        %w[cleared not_applicable].include?(source["rights"]) &&
          %w[confirmed not_applicable].include?(source["consent"])
      end
    when "editorial"
      %w[approved rejected].include?(decision)
    else
      false
    end
  end

  def with_lock(mode)
    raise "episode_package_store_invalid" if File.symlink?(@storage_root)

    FileUtils.mkdir_p(@storage_root, mode: 0o700)
    File.chmod(0o700, @storage_root)
    lock_path = File.join(@storage_root, ".lock")
    raise "episode_package_store_invalid" if File.symlink?(lock_path)

    File.open(lock_path, File::RDWR | File::CREAT, 0o600) do |lock|
      lock.chmod(0o600)
      lock.flock(mode)
      yield
    end
  end

  def write_unlocked(record)
    return false unless valid_record?(record)
    return false if JSON.generate(record).bytesize > MAX_RECORD_BYTES

    path = record_path(record.fetch("package_id"))
    Tempfile.create(["episode-package-draft", ".json"], @storage_root) do |temporary|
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
end
