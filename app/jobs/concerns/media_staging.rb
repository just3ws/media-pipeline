# frozen_string_literal: true

require "fileutils"

# Shared local staging for the enrich and publish lanes.
#
# Cloud masters are streamed into a per-lane staging subdirectory so each lane
# holds at most one local working copy (WIP 1 per lane, two masters peak).
# Transient backpressure raises StagingDeferred, which callers convert into a
# reschedule instead of a failure.
module MediaStaging
  extend ActiveSupport::Concern

  # Raised for transient staging backpressure that should defer, never fail, an asset.
  class StagingDeferred < StandardError; end

  # ponytail: fixed defer interval inlined: single-operator conveyor with WIP=1 per lane;
  # upgrade trigger: multiple concurrent staging slots or tunable backoff needed.
  STAGING_DEFER_WAIT = 2.minutes

  STAGING_MAX_RETRIES = 120

  private

  def lane_staging_dir(lane)
    File.join(PipelineConfigService.staging_dir, lane.to_s)
  end

  def stage_working_file(source_path, lane: :enrich, asset_id: nil, on_progress: nil)
    return source_path if source_path.blank?

    cloud_source = cloud_backed_path?(source_path)
    unless File.exist?(source_path)
      raise StagingDeferred, "Cloud source is not currently available: #{File.basename(source_path)}" if cloud_source

      return source_path
    end
    return source_path unless cloud_source

    # Guard: Ensure minimum free disk headroom before downloading cloud files
    if available_disk_space_bytes < PipelineConfigService.safety_floor_bytes
      raise "Local NVMe storage degraded (< #{PipelineConfigService.safety_floor_gb} GB available). Halting cloud file download."
    end

    staging_dir = lane_staging_dir(lane)
    FileUtils.mkdir_p(staging_dir)
    acquire_lane_staging_lock!(staging_dir)
    lock_transferred = false
    begin
      asset_staging_dir = asset_id.present? ? File.join(staging_dir, asset_id.to_s) : staging_dir
      FileUtils.mkdir_p(asset_staging_dir)
      dest_path = File.join(asset_staging_dir, File.basename(source_path))

      # A held lane lock proves no active job owns these files. Remove orphaned
      # copies from interrupted jobs, but retain this asset's partial for resume.
      Dir.glob(File.join(staging_dir, "**", "*.{mp4,mov,m4v,mkv}")).each do |path|
        FileUtils.rm_f(path) unless path == dest_path
      end
      Dir.glob(File.join(staging_dir, "*")).each do |path|
        FileUtils.rm_rf(path) if File.directory?(path) && path != asset_staging_dir
      end

      begin
        target_size = File.size(source_path)
      rescue Errno::ENOENT
        raise StagingDeferred, "Cloud source disappeared while staging: #{File.basename(source_path)}"
      end
      if File.exist?(dest_path) && File.size(dest_path) > target_size
        FileUtils.rm_f(dest_path)
      end

      if File.exist?(dest_path) && File.size(dest_path) == target_size
        result_path = dest_path
      else
        # Check if a copy already exists in canonical local NVMe ingress.
        local_candidate = nil
        unless local_ingress_is_cloud_symlink?
          local_candidate = Dir.glob(File.join(PipelineConfigService.local_base, "*", "{pending,enriched}", File.basename(source_path))).first
        end
        if local_candidate.present? && File.exist?(local_candidate) && File.size(local_candidate) == target_size
          result_path = local_candidate
        else
          stream_cloud_file(source_path, dest_path, target_size, on_progress: on_progress)
          result_path = dest_path
        end
      end
      lock_transferred = true
      result_path
    ensure
      release_lane_staging_lock! unless lock_transferred
    end
  end

  def cloud_backed_path?(source_path)
    path = File.expand_path(source_path.to_s)
    return true if path.include?("/CloudStorage/")

    # The configured ingress root is a symlink directly into My Drive on this host.
    # Compare the lexical ingress path so this check never has to open a dataless file.
    local_base = File.expand_path(PipelineConfigService.local_base)
    path_is_in_symlinked_ingress = path == local_base || path.start_with?("#{local_base}#{File::SEPARATOR}")

    local_ingress_is_cloud_symlink? && path_is_in_symlinked_ingress
  end

  def local_ingress_is_cloud_symlink?
    File.symlink?(File.expand_path(PipelineConfigService.local_root))
  end

  def acquire_lane_staging_lock!(staging_dir)
    lock_path = File.join(staging_dir, ".staging.lock")
    lock_file = File.open(lock_path, File::RDWR | File::CREAT, 0o600)
    unless lock_file.flock(File::LOCK_EX | File::LOCK_NB)
      lock_file.close
      raise StagingDeferred, "Another active job owns the #{File.basename(staging_dir)} staging slot."
    end

    @lane_staging_lock_file = lock_file
  rescue Errno::EWOULDBLOCK, Errno::EAGAIN
    lock_file&.close unless lock_file&.closed?
    raise StagingDeferred, "Another active job owns the #{File.basename(staging_dir)} staging slot."
  end

  def release_lane_staging_lock!
    lock_file = @lane_staging_lock_file
    @lane_staging_lock_file = nil
    lock_file&.close unless lock_file&.closed?
  end

  # Stream virtual file in 1 MB chunks with seek resumption to handle APFS FileProvider faults
  def stream_cloud_file(source_path, dest_path, target_size, on_progress: nil)
    retries = 0
    last_size = File.exist?(dest_path) ? File.size(dest_path) : 0

    while (current_size = File.exist?(dest_path) ? File.size(dest_path) : 0) < target_size
      if current_size > last_size
        retries = 0
        last_size = current_size
      end

      begin
        File.open(source_path, "rb") do |src|
          src.seek(current_size)
          File.open(dest_path, "ab") do |dst|
            while (chunk = src.read(1024 * 1024))
              dst.write(chunk)
              on_progress&.call(dst.pos, target_size)
            end
          end
        end
        copied_size = File.exist?(dest_path) ? File.size(dest_path) : 0
        if copied_size <= current_size
          retries += 1
          raise StagingDeferred, "Cloud source made no read progress after #{retries} attempts: #{File.basename(source_path)}" if retries > STAGING_MAX_RETRIES

          Rails.logger.warn("stage_working_file: No bytes received from #{File.basename(source_path)} at #{current_size}/#{target_size}. Retrying (#{retries}/#{STAGING_MAX_RETRIES}).")
          sleep 3
        end
      rescue Errno::EPERM => e
        Rails.logger.warn("stage_working_file: Fallback copy via system cp on #{File.basename(source_path)} (#{e.class}: #{e.message})")
        break if system("/bin/cp", source_path, dest_path) && File.exist?(dest_path) && File.size(dest_path) == target_size

        raise "Cloud storage file access denied by OS permissions (#{e.message}). Ensure Full Disk Access is active or stage file to #{PipelineConfigService.local_root}."
      rescue Errno::EDEADLK, Errno::ETIMEDOUT, Errno::ENOENT => e
        retries += 1
        raise StagingDeferred, "Cloud storage file streaming error after #{STAGING_MAX_RETRIES} attempts: #{e.message}. Deferring." if retries > STAGING_MAX_RETRIES

        pause_reason = e.is_a?(Errno::ENOENT) ? "Cloud source temporarily unavailable" : "APFS dataless pause"
        Rails.logger.warn("stage_working_file: #{pause_reason} on #{File.basename(source_path)} at #{current_size}/#{target_size} bytes. Pausing 3s (#{retries}/#{STAGING_MAX_RETRIES}).")
        sleep 3
      rescue IOError => e
        raise unless e.message.match?(/resource deadlock avoided|timed out|temporarily unavailable/i)

        retries += 1
        raise StagingDeferred, "Cloud storage read deferred after #{STAGING_MAX_RETRIES} attempts: #{e.message}." if retries > STAGING_MAX_RETRIES

        Rails.logger.warn("stage_working_file: File Provider read backpressure on #{File.basename(source_path)} at #{current_size}/#{target_size} bytes. Pausing 3s (#{retries}/#{STAGING_MAX_RETRIES}).")
        sleep 3
      end
    end
  end

  def release_working_file(asset, working_file)
    return if working_file.blank? || working_file == asset.file_path || !File.exist?(working_file)
    return unless working_file.start_with?(PipelineConfigService.staging_dir)

    asset_staging_dir = File.dirname(working_file)
    lane_dir = @lane_staging_lock_file && File.dirname(@lane_staging_lock_file.path)
    if lane_dir.present? && asset_staging_dir != lane_dir
      FileUtils.rm_rf(asset_staging_dir)
    else
      FileUtils.rm_f(working_file)
    end
  ensure
    release_lane_staging_lock!
  end

  def available_disk_space_bytes
    output = `df -k / | tail -1`.strip.split(/\s+/)
    output[3].to_i * 1024
  rescue StandardError
    10.gigabytes
  end
end
