# frozen_string_literal: true

require "fileutils"

# Recurring job that pops the next queued clip-montage manifest from
# storage/clip_montages/queue/, renders a vertical 1080x1920 Short with
# Strategy C audio conditioning, stages it into the target's staged/ intake
# folder, and archives the manifest to storage/clip_montages/completed/.
# Staged Shorts still flow through mandatory editorial, title, and quota gates.
class ClipMontageExtractJob < ApplicationJob
  queue_as :default
  limits_concurrency to: 1, key: -> { "clip_montage_extract" }, duration: 1.hour

  def self.queue_dir
    Rails.root.join("storage", "clip_montages", "queue").to_s
  end

  def self.completed_dir
    Rails.root.join("storage", "clip_montages", "completed").to_s
  end

  def perform(queue_dir: self.class.queue_dir, completed_dir: self.class.completed_dir, stage: true)
    FileUtils.mkdir_p(queue_dir)
    candidates = Dir.glob(File.join(queue_dir, "*.{yml,yaml,json}")).sort
    if candidates.empty? && ENV["CLIP_MONTAGE_AUTO_DISCOVER"] == "true"
      Rails.logger.info("ClipMontageExtractJob: queue empty and CLIP_MONTAGE_AUTO_DISCOVER=true; running discovery")
      ClipMontageDiscoveryService.discover(
        target_slug: ENV.fetch("CLIP_MONTAGE_DISCOVERY_TARGET", "ramblin-amblin"),
        enqueue: true,
        queue_dir: queue_dir
      )
      candidates = Dir.glob(File.join(queue_dir, "*.{yml,yaml,json}")).sort
    end

    manifest_path = candidates.first
    return nil unless manifest_path

    Rails.logger.info("ClipMontageExtractJob: extracting #{File.basename(manifest_path)}")
    manifest = ClipMontageBuilderService.load_manifest(manifest_path)
    result = ClipMontageBuilderService.build(manifest, stage: stage)

    FileUtils.mkdir_p(completed_dir)
    FileUtils.chmod(0o700, completed_dir)
    stamp = Time.current.utc.strftime("%Y%m%dT%H%M%SZ")
    archived_path = File.join(completed_dir, "#{stamp}_#{File.basename(manifest_path)}")
    FileUtils.mv(manifest_path, archived_path)

    Rails.logger.info(
      "ClipMontageExtractJob: completed #{File.basename(manifest_path)} " \
      "(duration=#{result.duration_seconds}s staged=#{result.staged_path.present?})"
    )
    result
  end
end
