# frozen_string_literal: true

require "fileutils"
require "json"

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

  def self.held_dir
    Rails.root.join("storage", "clip_montages", "held").to_s
  end

  def perform(queue_dir: self.class.queue_dir, completed_dir: self.class.completed_dir, stage: true)
    FileUtils.mkdir_p(queue_dir)
    candidates = Dir.glob(File.join(queue_dir, "*.{yml,yaml,json}")).sort
    if candidates.empty? && ENV.fetch("CLIP_MONTAGE_AUTO_DISCOVER", "true") == "true"
      target_slug = ENV.fetch("CLIP_MONTAGE_DISCOVERY_TARGET", "ramblin-amblin")
      unless MediaTarget.exists?(slug: target_slug)
        Rails.logger.warn("ClipMontageExtractJob: discovery target #{target_slug} is not configured")
        return nil
      end

      Rails.logger.info("ClipMontageExtractJob: queue empty; discovering public sources for #{target_slug}")
      begin
        ClipMontageDiscoveryService.discover(target_slug: target_slug, enqueue: true, queue_dir: queue_dir)
      rescue ArgumentError => e
        raise unless e.message.start_with?("No eligible VTT assets found")

        Rails.logger.info("ClipMontageExtractJob: no eligible public source transcripts; waiting for the next scheduled run")
        return nil
      end
      candidates = Dir.glob(File.join(queue_dir, "*.{yml,yaml,json}")).sort
    end

    manifest_path = select_next_manifest(candidates, completed_dir: completed_dir)
    return nil unless manifest_path

    Rails.logger.info("ClipMontageExtractJob: extracting #{File.basename(manifest_path)}")
    begin
      manifest = ClipMontageBuilderService.load_manifest(manifest_path)
      result = ClipMontageBuilderService.build(manifest, stage: stage)
      target = MediaTarget.find_by(slug: manifest["target_slug"].to_s)
      stamp_delayed_publish_sidecar!(result.staged_path, manifest) if stage && result.staged_path.present?
      if stage && result.staged_path.present? && target && !target.editorial_review_required?
        promotion = StagingPromotionService.promote(file_path: result.staged_path, target_slug: target.slug)
        if (asset = MediaAsset.find_by(id: promotion[:asset_id]))
          asset.update!(sidecar_data: asset.sidecar_data.to_h.merge("publish_at" => delayed_publish_at.iso8601))
        end
        Rails.logger.info("ClipMontageExtractJob: promoted generated clip into hydration (asset_id=#{promotion[:asset_id]})")
      end
    rescue MediaStaging::StagingDeferred => e
      Rails.logger.warn("ClipMontageExtractJob: staging deferred for #{File.basename(manifest_path)} (#{e.message}); keeping manifest in queue")
      return nil
    rescue ClipMontageBuilderService::SourceGuard => e
      hold_manifest!(manifest_path, e)
      Rails.logger.warn("ClipMontageExtractJob: held #{File.basename(manifest_path)} (#{e.message})")
      return nil
    end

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

  private

  def hold_manifest!(manifest_path, error)
    FileUtils.mkdir_p(self.class.held_dir)
    FileUtils.chmod(0o700, self.class.held_dir)
    stamp = Time.current.utc.strftime("%Y%m%dT%H%M%SZ")
    held_path = File.join(self.class.held_dir, "#{stamp}_#{File.basename(manifest_path)}")
    FileUtils.mv(manifest_path, held_path)
    File.write("#{held_path}.reason.json", JSON.pretty_generate({
      "reason_code" => error.code,
      "asset_id" => error.asset_id,
      "explanation" => "The source video is currently private or has no remote publication. Select a public or evergreen source before rebuilding this clip."
    }))
    FileUtils.chmod(0o600, held_path)
    FileUtils.chmod(0o600, "#{held_path}.reason.json")
  end

  def select_next_manifest(candidates, completed_dir:)
    return nil if candidates.empty?

    last_completed = Dir.glob(File.join(completed_dir, "*.{yml,yaml,json}")).max_by { |p| File.basename(p) }
    last_target = last_completed ? (ClipMontageBuilderService.load_manifest(last_completed)["target_slug"].to_s rescue nil) : nil
    return candidates.first if last_target.blank?

    alternating = candidates.find do |path|
      (ClipMontageBuilderService.load_manifest(path)["target_slug"].to_s rescue nil) != last_target
    end
    alternating || candidates.first
  end

  def delayed_publish_at
    PipelineConfigService.clip_publish_delay_hours.hours.from_now.utc
  end

  def stamp_delayed_publish_sidecar!(staged_path, manifest)
    sidecar_path = staged_path.sub(/\.[^.]+\z/, ".yml")
    existing = File.file?(sidecar_path) ? (YAML.safe_load_file(sidecar_path, permitted_classes: [Date, Time], aliases: false) || {}) : {}
    payload = existing.merge(
      "title" => existing["title"].presence || manifest["title"],
      "publish_at" => delayed_publish_at.iso8601
    ).compact
    File.write(sidecar_path, YAML.dump(payload))
  rescue StandardError => e
    Rails.logger.warn("ClipMontageExtractJob: failed to write delayed publish sidecar (#{e.message})")
  end
end
