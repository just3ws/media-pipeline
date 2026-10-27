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

  def stage_working_file(source_path, lane: :enrich)
    return source_path if source_path.blank? || !File.exist?(source_path)
    return source_path unless source_path.to_s.include?("CloudStorage")

    # Guard: Ensure minimum free disk headroom before downloading cloud files
    if available_disk_space_bytes < PipelineConfigService.safety_floor_bytes
      raise "Local NVMe storage degraded (< #{PipelineConfigService.safety_floor_gb} GB available). Halting cloud file download."
    end

    staging_dir = lane_staging_dir(lane)
    FileUtils.mkdir_p(staging_dir)
    dest_path = File.join(staging_dir, File.basename(source_path))

    # WIP limit: strictly guarantee at most one active staged file per lane
    existing_other = Dir.glob(File.join(staging_dir, "*.{mp4,mov,m4v,mkv}")).reject { |p| p == dest_path }
    if existing_other.any?
      raise StagingDeferred, "WIP limit exceeded: #{existing_other.size} active download already in #{lane} staging."
    end

    target_size = File.size(source_path)
    return dest_path if File.exist?(dest_path) && File.size(dest_path) == target_size

    # Check if a copy already exists in canonical local NVMe ingress
    local_candidate = Dir.glob(File.join(PipelineConfigService.local_base, "*", "{pending,enriched}", File.basename(source_path))).first
    return local_candidate if local_candidate.present? && File.exist?(local_candidate) && File.size(local_candidate) == target_size

    stream_cloud_file(source_path, dest_path, target_size)
    dest_path
  end

  # Stream virtual file in 1 MB chunks with seek resumption to handle APFS FileProvider faults
  def stream_cloud_file(source_path, dest_path, target_size)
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
            end
          end
        end
      rescue Errno::EPERM => e
        Rails.logger.warn("stage_working_file: Fallback copy via system cp on #{File.basename(source_path)} (#{e.class}: #{e.message})")
        break if system("/bin/cp", source_path, dest_path) && File.exist?(dest_path) && File.size(dest_path) == target_size

        raise "Cloud storage file access denied by OS permissions (#{e.message}). Ensure Full Disk Access is active or stage file to #{PipelineConfigService.local_root}."
      rescue Errno::EDEADLK, Errno::ETIMEDOUT => e
        retries += 1
        raise StagingDeferred, "Cloud storage file streaming error after #{STAGING_MAX_RETRIES} attempts: #{e.message}. Deferring." if retries > STAGING_MAX_RETRIES

        Rails.logger.warn("stage_working_file: APFS dataless pause on #{File.basename(source_path)} at #{current_size}/#{target_size} bytes. Pausing 3s (#{retries}/#{STAGING_MAX_RETRIES}).")
        sleep 3
      end
    end
  end

  def release_working_file(asset, working_file)
    return if working_file.blank? || working_file == asset.file_path || !File.exist?(working_file)
    return unless working_file.start_with?(PipelineConfigService.staging_dir)

    FileUtils.rm_f(working_file)
  end

  def available_disk_space_bytes
    output = `df -k / | tail -1`.strip.split(/\s+/)
    output[3].to_i * 1024
  rescue StandardError
    10.gigabytes
  end
end
