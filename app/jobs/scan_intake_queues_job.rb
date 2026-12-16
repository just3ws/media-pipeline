# frozen_string_literal: true

require "fileutils"

class ScanIntakeQueuesJob < ApplicationJob
  include MediaStaging

  queue_as :default
  limits_concurrency to: 1, key: -> { PipelineConfigService.scan_concurrency_key }

  def perform
    tracer = OpenTelemetry.tracer_provider.tracer("media-pipeline")
    tracer.in_span("queues.scan") do |span|
      # 1. Automatic Quota Reset Sweeper: Unblocks any quota-blocked assets if cooldown expired
      unblocked = YoutubeQuotaService.unblock_expired_assets!
      span.set_attribute("queues.unblocked_after_reset_count", unblocked) if unblocked.positive?

      # 1b. Daily Report Catch-Up: If the 06:00 CT report was missed while offline, generate it now
      begin
        DailyActivityReportService.ensure_current!
      rescue StandardError => e
        Rails.logger.warn("ScanIntakeQueuesJob: Daily report catch-up failed: #{e.message}")
      end

      # 2. Quota Cooldown Check & Dispatcher Trigger
      # In the partitioned architecture, quota cooldown gates YouTube publishing, NOT local enrichment.
      # Local Whisper transcription and enrichment burn down independently.
      PublishDispatchJob.perform_later

      # 2b. Corrupt File Sweeper: Quarantines settled zero-byte or corrupt files before WIP check
      intake_roots = find_intake_roots
      intake_scan = scan_pending_files!(intake_roots)
      quarantined = intake_scan[:quarantined]
      span.set_attribute("queues.corrupt_quarantined_count", quarantined) if quarantined.positive?
      recover_orphaned_hydrations!

      # 3. WIP Limit: Guarantee at most one active video asset in flight or pending
      if in_flight_processing?
        Rails.logger.info("ScanIntakeQueuesJob: In-flight or pending media asset exists. WIP limit (1) enforced.")
        span.set_attribute("queues.wip_throttled", true)
        return 0
      end

      # 4. Safety Floor: Abort scan if disk headroom is below configured safety floor
      if available_disk_space_bytes < PipelineConfigService.safety_floor_bytes
        Rails.logger.warn("ScanIntakeQueuesJob: Disk headroom degraded (< #{PipelineConfigService.safety_floor_gb} GB). Halting scan.")
        span.set_attribute("queues.disk_degraded", true)
        return 0
      end

      candidate = find_first_eligible_candidate(intake_scan[:files])

      if candidate
        target, video_path = candidate
        filename = File.basename(video_path)

        asset = MediaAsset.find_or_initialize_by(
          media_target: target,
          filename: filename
        )
        initial_target_defaults = if asset.new_record?
                                    {
                                      privacy: target.default_privacy || "unlisted",
                                      editorial_review_required: target.editorial_review_required?
                                    }
        else
                                    {}
        end

        asset.assign_attributes(
          **initial_target_defaults,
          original_filename: asset.original_filename.presence || filename,
          file_path: video_path,
          file_size_bytes: File.size(video_path)
        )
        asset.save!
        asset.transition_queue_dir!("hydrating")
        asset.begin_hydration! if asset.may_begin_hydration?
        asset.record_event!("detected", from_status: nil, to_status: "hydrating", details: { "path" => asset.file_path, "bytes" => asset.file_size_bytes })
        run_id = PanoramicTrailService.start!(
          asset: asset,
          actor_kind: target.test_only? ? "operator" : "filesystem_intake",
          intent_id: target.test_only? ? PanoramicTrailService::TEST_TRACER_INTENT_ID : "process_media_for_publication",
          trigger: target.test_only? ? "synthetic_tracer_fixture_detected" : "pending_directory_detected",
          boundary_uri: "maildir://#{target.slug}/pending"
        )

        # Record the handoff egress UUID before enqueueing so HydrateMediaAssetJob inherits causation_id.
        PanoramicTrailService.checkpoint!(
          asset: asset,
          run_id: run_id,
          point_id: "intake.handoff_to_hydration",
          stage: "intake",
          component: "media-pipeline",
          outcome: "exit",
          boundary_role: "handoff",
          boundary_uri: "solid_queue://media_hydrate/HydrateMediaAssetJob",
          details: { "component_status" => "hydration_queued" }
        )
        HydrateMediaAssetJob.perform_later(asset.id)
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
    return true if MediaAsset.where(status: :hydrating).exists?
    return true if MediaAsset.enrich_in_flight.exists?

    # Check for active solid queue executions in the enrich queue
    active_job_ids = SolidQueue::ClaimedExecution.joins(:job).where(solid_queue_jobs: { queue_name: PipelineConfigService.enrich_queue }).pluck(:job_id) +
                     SolidQueue::ReadyExecution.joins(:job).where(solid_queue_jobs: { queue_name: PipelineConfigService.enrich_queue }).pluck(:job_id) +
                     SolidQueue::ClaimedExecution.joins(:job).where(solid_queue_jobs: { queue_name: PipelineConfigService.hydrate_queue }).pluck(:job_id) +
                     SolidQueue::ReadyExecution.joins(:job).where(solid_queue_jobs: { queue_name: PipelineConfigService.hydrate_queue }).pluck(:job_id)

    return false if active_job_ids.empty?

    # Verify that executions belong to an asset in an automatic lifecycle state.
    SolidQueue::Job.where(id: active_job_ids).any? do |job|
      asset_id = job.arguments&.dig("arguments", 0) || job.arguments&.first
      next true unless asset_id

      asset = MediaAsset.find_by(id: asset_id)
      !asset || asset.hydrating? || asset.processing? || asset.enriching? || asset.pending?
    end
  end

  def available_disk_space_bytes
    output = `df -k / | tail -1`.strip.split(/\s+/)
    output[3].to_i * 1024
  rescue StandardError
    10.gigabytes
  end

  def scan_pending_files!(intake_roots)
    quarantined = 0
    files = []
    MediaTarget.find_each do |target|
      intake_roots.each do |base_dir|
        pending_dir = File.join(base_dir, target.slug, "pending")
        next unless Dir.exist?(pending_dir) rescue false

        begin
          Dir.glob(File.join(pending_dir, "*.{mp4,mov,m4v,mkv}")).each do |video_path|
            unless cloud_backed_path?(video_path)
              reason = IntakeQuarantineService.corrupt_reason(video_path)
              if reason
                IntakeQuarantineService.quarantine!(video_path, reason)
                quarantined += 1
                next
              end
            end

            files << [target, video_path]
          end
        rescue Errno::EPERM, Errno::EACCES, Errno::ENOENT => e
          Rails.logger.debug("[ScanIntakeQueuesJob] Skipping restricted directory #{pending_dir}: #{e.class}")
        end
      end
    end
    { files: files, quarantined: quarantined }
  end

  def find_first_eligible_candidate(files)
    filenames = files.map { |_target, path| File.basename(path) }.uniq
    target_ids = files.map { |target, _path| target.id }.uniq
    known_assets = MediaAsset.where(media_target_id: target_ids, filename: filenames)
                             .index_by { |asset| [asset.media_target_id, asset.filename] }
    candidates = files.filter_map do |target, video_path|
      fname = File.basename(video_path)
      asset = known_assets[[target.id, fname]]
      # Only unclaimed staged or pending records may enter automatic intake.
      next if asset && (asset.cancel_requested_at || !%w[staged pending].include?(asset.status))

      [target, video_path, file_age_timestamp(video_path)]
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
    PipelineConfigService.unique_intake_roots
  end

  def recover_orphaned_hydrations!
    MediaAsset.where(status: :hydrating).where("updated_at < ?", 5.minutes.ago).find_each do |asset|
      queued = SolidQueue::Job.where(queue_name: PipelineConfigService.hydrate_queue, finished_at: nil).any? do |job|
        arguments = job.arguments
        asset_id = arguments.is_a?(Hash) ? Array(arguments["arguments"]).first : Array(arguments).first
        asset_id.to_s == asset.id.to_s
      end
      next if queued

      HydrateMediaAssetJob.perform_later(asset.id)
      asset.record_event!("hydration_job_recovered", from_status: "hydrating", to_status: "hydrating", details: { "stale_seconds" => (Time.current - asset.updated_at).to_i })
    end
  end

  def stable_file?(path)
    return false unless File.exist?(path)

    s0 = File.size(path)
    return false if s0.zero?
    modified_at = File.mtime(path)

    sleep_duration_1 = Rails.env.test? ? 0.01 : 3.0
    sleep(sleep_duration_1)
    return false unless File.exist?(path)

    s1 = File.size(path)
    return false if s1 != s0 || File.mtime(path) != modified_at

    sleep_duration_2 = Rails.env.test? ? 0.01 : 2.0
    sleep(sleep_duration_2)
    return false unless File.exist?(path)

    s2 = File.size(path)
    s2 == s1 && s2.positive? && File.mtime(path) == modified_at
  rescue Errno::EDEADLK, Errno::ETIMEDOUT, Errno::ENOENT => e
    Rails.logger.info("ScanIntakeQueuesJob: Deferring unstable cloud source #{File.basename(path)} (#{e.class}).")
    false
  end
end
