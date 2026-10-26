# frozen_string_literal: true

require "fileutils"

class ScanIntakeQueuesJob < ApplicationJob
  queue_as :default
  limits_concurrency to: 1, key: -> { "scan_intake_queues_global" }

  LOCAL_BASE = File.expand_path("~/.local/var/media_intake/whoistechcmty")
  MIN_FREE_DISK_BYTES = 10.gigabytes

  def perform
    tracer = OpenTelemetry.tracer_provider.tracer("media-pipeline")
    tracer.in_span("queues.scan") do |span|
      # 1. Automatic Quota Reset Sweeper: Unblocks any quota-blocked assets if cooldown expired
      unblocked = YoutubeQuotaService.unblock_expired_assets!
      span.set_attribute("queues.unblocked_after_reset_count", unblocked) if unblocked.positive?

      # 2. Quota Cooldown Pre-flight: Halt scan if quota exhaustion cooldown is active
      if YoutubeQuotaService.in_cooldown?
        Rails.logger.info("ScanIntakeQueuesJob: YouTube API quota cooldown active until 2:00 AM CT. Halting scan.")
        span.set_attribute("youtube.quota_in_cooldown", true)
        return 0
      end

      # 2b. Corrupt File Sweeper: Quarantines settled zero-byte or corrupt files before WIP check
      intake_roots = find_intake_roots
      quarantined = sweep_corrupt_files!(intake_roots)
      span.set_attribute("queues.corrupt_quarantined_count", quarantined) if quarantined.positive?

      # 3. WIP Limit: Guarantee at most one active video asset in flight or pending
      if in_flight_processing?
        Rails.logger.info("ScanIntakeQueuesJob: In-flight or pending media asset exists. WIP limit (1) enforced.")
        span.set_attribute("queues.wip_throttled", true)
        return 0
      end

      # 4. Safety Floor: Abort scan if disk headroom is below 10 GB
      if available_disk_space_bytes < MIN_FREE_DISK_BYTES
        Rails.logger.warn("ScanIntakeQueuesJob: Disk headroom degraded (< 10 GB). Halting scan.")
        span.set_attribute("queues.disk_degraded", true)
        return 0
      end

      intake_roots = find_intake_roots
      candidate = find_first_eligible_candidate(intake_roots)

      if candidate
        target, video_path = candidate
        filename = File.basename(video_path)

        asset = MediaAsset.find_or_initialize_by(
          media_target: target,
          filename: filename
        )

        asset.assign_attributes(
          original_filename: asset.original_filename.presence || filename,
          file_path: video_path,
          file_size_bytes: File.size(video_path),
          status: :pending
        )
        asset.save!
        asset.record_event!("detected", from_status: nil, to_status: "pending", details: { "path" => video_path, "bytes" => File.size(video_path) })

        # Enqueue strictly this single asset to maintain WIP = 1
        ProcessMediaAssetJob.perform_later(asset.id)
        span.set_attribute("queues.discovered_count", 1)
        Rails.logger.info("ScanIntakeQueuesJob: Enqueued single asset #{asset.id} (#{filename}) under WIP limit.")
        1
      else
        span.set_attribute("queues.discovered_count", 0)
        0
      end
    end
  end

  private

  def in_flight_processing?
    return true if MediaAsset.where(status: :processing).exists?

    # Check for active solid queue executions (either queued/ready or currently claimed by a worker)
    active_job_ids = SolidQueue::ClaimedExecution.joins(:job).where(solid_queue_jobs: { queue_name: "media_processing" }).pluck(:job_id) +
                     SolidQueue::ReadyExecution.joins(:job).where(solid_queue_jobs: { queue_name: "media_processing" }).pluck(:job_id)

    return false if active_job_ids.empty?

    # Verify that the active executions belong to pending or in-flight assets
    SolidQueue::Job.where(id: active_job_ids).any? do |job|
      asset_id = job.arguments&.dig("arguments", 0) || job.arguments&.first
      next true unless asset_id

      asset = MediaAsset.find_by(id: asset_id)
      !asset || asset.processing? || asset.pending?
    end
  end

  def available_disk_space_bytes
    output = `df -k / | tail -1`.strip.split(/\s+/)
    output[3].to_i * 1024
  rescue StandardError
    10.gigabytes
  end

  def sweep_corrupt_files!(intake_roots)
    quarantined = 0
    MediaTarget.find_each do |target|
      intake_roots.each do |base_dir|
        pending_dir = File.join(base_dir, target.slug, "pending")
        next unless Dir.exist?(pending_dir) rescue false

        begin
          Dir.glob(File.join(pending_dir, "*.{mp4,mov,m4v,mkv}")).each do |video_path|
            next unless (reason = IntakeQuarantineService.corrupt_reason(video_path))

            IntakeQuarantineService.quarantine!(video_path, reason)
            quarantined += 1
          end
        rescue Errno::EPERM, Errno::EACCES, Errno::ENOENT => e
          Rails.logger.debug("[ScanIntakeQueuesJob] Skipping restricted directory #{pending_dir}: #{e.class}")
        end
      end
    end
    quarantined
  end

  def find_first_eligible_candidate(intake_roots)
    candidates = []

    MediaTarget.find_each do |target|
      intake_roots.each do |base_dir|
        pending_dir = File.join(base_dir, target.slug, "pending")
        next unless Dir.exist?(pending_dir) rescue false

        begin
          Dir.glob(File.join(pending_dir, "*.{mp4,mov,m4v,mkv}")).each do |video_path|
            if (reason = IntakeQuarantineService.corrupt_reason(video_path))
              IntakeQuarantineService.quarantine!(video_path, reason)
              next
            end

            fname = File.basename(video_path)
            asset = MediaAsset.find_by(media_target: target, filename: fname)
            # Skip if already processed, processing, blocked, or failed
            next if asset && (asset.processed? || asset.processing? || asset.blocked? || asset.failed?)

            candidates << [target, video_path, file_age_timestamp(video_path)]
          end
        rescue Errno::EPERM, Errno::EACCES, Errno::ENOENT => e
          Rails.logger.debug("[ScanIntakeQueuesJob] Skipping restricted directory #{pending_dir}: #{e.class}")
        end
      end
    end

    # Prioritize local NVMe intake candidates before virtual cloud storage files, then FIFO by age
    sorted_candidates = candidates.sort_by do |_target, path, age|
      is_cloud = path.to_s.include?("CloudStorage") ? 1 : 0
      [is_cloud, age]
    end

    # Test multi-sample file stability strictly on the top candidates in chronological order
    sorted_candidates.each do |target, video_path, _age|
      return [target, video_path] if stable_file?(video_path)
    end

    nil
  end

  def file_age_timestamp(path)
    filename = File.basename(path)
    # 1. Parse camera timestamp directly from VID_YYYYMMDD_HHMMSS or YYYYMMDD_HHMMSS
    if filename =~ /(?:VID_)?(\d{4})(\d{2})(\d{2})_(\d{2})(\d{2})(\d{2})/
      begin
        return Time.utc(Regexp.last_match(1).to_i, Regexp.last_match(2).to_i, Regexp.last_match(3).to_i,
                        Regexp.last_match(4).to_i, Regexp.last_match(5).to_i, Regexp.last_match(6).to_i)
      rescue ArgumentError
        # Invalid date components fallback
      end
    end

    # 2. APFS creation time / birthtime if supported
    begin
      return File.birthtime(path)
    rescue NotImplementedError, Errno::ENOSYS
      # Fallback
    end

    # 3. Modification time fallback
    File.mtime(path) rescue Time.current
  end

  def find_intake_roots
    roots = [LOCAL_BASE]
    gdrive_pattern = File.expand_path("~/Library/CloudStorage/GoogleDrive-*/My Drive/Media Intake/whoistechcmty")
    gdrive_match = begin
      match = Dir.glob(gdrive_pattern).first
      if match && Dir.exist?(match)
        Dir.children(match)
        match
      end
    rescue Errno::EPERM, Errno::EACCES, Errno::ENOENT
      nil
    end
    roots << gdrive_match if gdrive_match
    roots
  end

  def stable_file?(path)
    return false unless File.exist?(path)

    s0 = File.size(path)
    return false if s0.zero?

    sleep_duration_1 = Rails.env.test? ? 0.01 : 3.0
    sleep(sleep_duration_1)
    return false unless File.exist?(path)

    s1 = File.size(path)
    return false if s1 != s0

    sleep_duration_2 = Rails.env.test? ? 0.01 : 2.0
    sleep(sleep_duration_2)
    return false unless File.exist?(path)

    s2 = File.size(path)
    s2 == s1 && s2.positive?
  end
end
