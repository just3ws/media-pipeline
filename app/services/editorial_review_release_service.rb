# frozen_string_literal: true

require "digest"
require "fileutils"

class EditorialReviewReleaseService
  class Held < StandardError; end

  BATCH_TIERS = %i[curated_vault solo_desk].freeze
  FAILURE_COMPANIONS = %w[.blocked.json .error.log .state.json].freeze
  REVIEWER = "local_operator (cli)".freeze

  def self.holds(target: nil)
    scope = MediaAsset.where(status: :blocked).where("error_message LIKE ? OR error_message LIKE ?",
      "Editorial review required%", "Title review required%")
    scope = scope.where(media_target: target) if target
    scope.includes(:media_target, :editorial_review).order(:id)
  end

  def inspect_asset(asset, batch: false)
    {
      id: asset.id,
      target: asset.media_target.slug,
      status: asset.status,
      hold: asset.error_message.to_s[/\A(?:Editorial|Title) review required/],
      title_review: asset.sidecar_data.to_h.dig("title_review", "status"),
      editorial_decision: asset.editorial_review&.decision || ("policy_waived" if asset.editorial_review_waived?),
      av_grade: asset.sidecar_data.to_h.dig("auto_grade", "overall", "score"),
      release_blocker: release_blocker(asset, batch: batch)
    }
  end

  def release!(asset, batch: false, review_attributes: nil, rationale: nil)
    asset.with_lock do
      blocker = release_blocker(asset, batch: batch, manual_review: review_attributes.present?)
      raise Held, blocker if blocker

      from_path = asset.file_path
      destination = checked_destination(asset)
      if review_attributes
        unless asset.complete_editorial_review!(review_attributes, reviewer: REVIEWER, release: false).publication_cleared?
          raise Held, "editorial_review_incomplete"
        end
      end

      move_master!(asset, destination)
      asset.update!(file_path: destination, status: :enriched, error_message: nil, error_context: nil)
      asset.record_event!("editorial_hold_released", from_status: "blocked", details: {
        "source" => batch ? "cli_batch" : "cli", "rationale" => rationale,
        "editorial_review_id" => asset.editorial_review&.id,
        "target_policy" => ("no_human_editorial_review" unless asset.editorial_review&.persisted?)
      }.compact)
      ActiveRecord.after_all_transactions_commit do
        PublishDispatchJob.perform_later
        remove_failure_companions(from_path)
      end
    end
    asset
  end

  private

  def release_blocker(asset, batch:, manual_review: false)
    return "not_a_publication_review_hold" unless asset.publication_review_hold?
    return "cancellation_or_identity_hold" if asset.cancel_requested_at || asset.duplicate_of_id || asset.content_sha256.blank?
    return "upload_reconciliation_required" if asset.youtube_upload_session_url.present?
    return "target_requires_individual_review" if batch && asset.media_target.editorial_review_required? && !BATCH_TIERS.include?(asset.media_target.editorial_tier)
    title_status = asset.sidecar_data.to_h.dig("title_review", "status")
    return "title_review_unapproved" unless asset.title.present? && title_status != "review_required"
    return "episode_release_evidence_not_clear" if asset.episode_release_evidence_required? && !asset.editorial_publication_cleared?

    unless manual_review || asset.editorial_review_waived? || !asset.editorial_review_required?
      return "editorial_review_missing" unless asset.editorial_review
      return "editorial_review_incomplete" unless asset.editorial_publication_cleared?
    end

    other_guard = MediaPublicationGuardService.new.call(asset).fetch(:blocking_guards).find do |guard|
      guard.fetch(:key) != "editorial_review"
    end
    other_guard&.fetch(:key)
  end

  def checked_destination(asset)
    source = asset.file_path.to_s
    parent = File.dirname(source)
    unless File.basename(source) == asset.filename && File.basename(parent) == "blocked" &&
        File.basename(File.dirname(parent)) == asset.media_target.slug && within_intake_roots?(parent, asset.media_target.slug)
      raise Held, "invalid_blocked_source_path"
    end

    directory = File.join(File.dirname(parent), "enriched")
    raise Held, "invalid_destination_directory" if File.symlink?(directory)

    File.join(directory, asset.filename)
  end

  def within_intake_roots?(directory, target_slug)
    real_directory = File.realpath(directory)
    PipelineConfigService.unique_intake_roots.any? do |root|
      real_directory == File.join(File.realpath(root), target_slug, "blocked")
    rescue SystemCallError
      false
    end
  rescue SystemCallError
    false
  end

  # ponytail: the blocked catalog path remains the retry marker until the database commit.
  # Companions move first so a moved master always identifies a completed transfer.
  def move_master!(asset, destination)
    source = asset.file_path
    raise Held, "invalid_master_path" if File.symlink?(source) || File.symlink?(destination)

    if File.file?(destination)
      raise Held, "destination_master_conflict" if File.exist?(source)
      verify_master!(asset, destination)
      return
    end

    verify_master!(asset, source)
    FileUtils.mkdir_p(File.dirname(destination))
    moves = companion_paths(source, MediaAsset::COMPANION_EXTENSIONS - FAILURE_COMPANIONS).filter_map do |path|
      next unless File.exist?(path) || File.symlink?(path)

      to = File.join(File.dirname(destination), File.basename(path))
      if !File.file?(path) || File.symlink?(path) || File.exist?(to) || File.symlink?(to)
        raise Held, "companion_conflict"
      end
      [path, to]
    end
    moves.each { |from, to| File.rename(from, to) }
    File.rename(source, destination)
  rescue SystemCallError, IOError
    raise Held, "queue_move_deferred"
  end

  def verify_master!(asset, path)
    raise Held, "master_unavailable" unless MediaContentIdentityService.local_file_readable?(path, expected_size: asset.file_size_bytes)
    raise Held, "master_identity_mismatch" unless Digest::SHA256.file(path).hexdigest == asset.content_sha256
  end

  def companion_paths(path, extensions)
    stem = path.sub(/\.[^.\/]+\z/, "")
    extensions.flat_map { |extension| [stem + extension, path + extension] }.uniq
  end

  def remove_failure_companions(path)
    FileUtils.rm_f(companion_paths(path, FAILURE_COMPANIONS))
  end
end
