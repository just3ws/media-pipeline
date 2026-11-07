# frozen_string_literal: true

require "fileutils"
require "open3"

# Shared local staging for the enrich and publish lanes.
#
# Cloud masters are coordinated into a per-lane staging subdirectory so each lane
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

  private

  def lane_staging_dir(lane)
    File.join(PipelineConfigService.staging_dir, lane.to_s)
  end

  def stage_working_file(source_path, lane: :enrich, asset_id: nil, on_progress: nil, on_wait: nil)
    return source_path if source_path.blank?

    cloud_source = cloud_backed_path?(source_path)
    unless File.exist?(source_path)
      raise StagingDeferred, "Cloud source is not currently available: #{File.basename(source_path)}" if cloud_source

      return source_path
    end
    return source_path unless cloud_source

    staging_dir = lane_staging_dir(lane)
    FileUtils.mkdir_p(staging_dir)
    acquire_lane_staging_lock!(staging_dir)
    lock_transferred = false
    begin
      asset_staging_dir = asset_id.present? ? File.join(staging_dir, asset_id.to_s) : staging_dir
      FileUtils.mkdir_p(asset_staging_dir)
      dest_path = File.join(asset_staging_dir, File.basename(source_path))

      # A held lane lock proves no active job owns these files. Remove orphaned
      # copies but keep this destination until its coordinated replacement is complete.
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
          required_headroom = PipelineConfigService.safety_floor_bytes + target_size
          if available_disk_space_bytes < required_headroom
            raise StagingDeferred,
              "Insufficient disk headroom to stage source while preserving the #{PipelineConfigService.safety_floor_gb} GB safety floor."
          end

          stream_cloud_file(source_path, dest_path, target_size, on_progress: on_progress, on_wait: on_wait)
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

  # Coordinate the read so File Provider can materialize cloud-only sources before copying.
  def stream_cloud_file(source_path, dest_path, target_size, on_progress: nil, on_wait: nil)
    helper = Rails.root.join("bin/media_pipeline_coordinated_copy.swift").to_s
    started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    next_heartbeat = started_at + 60
    copying = false
    diagnostics = []

    Open3.popen2e("/usr/bin/swift", helper, source_path, dest_path, target_size.to_s) do |stdin, output, wait_thread|
      stdin.close
      loop do
        now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        wait_seconds = [next_heartbeat - now, 1].min.clamp(0.0, 1.0)
        if IO.select([output], nil, nil, wait_seconds)
          line = output.gets
          break unless line

          fields = line.chomp.split("\t")
          case fields[0]
          when "progress"
            copying = true
            on_progress&.call(fields[1].to_i, fields[2].to_i)
          when "complete"
            copying = true
          else
            diagnostics << line.strip
          end
        elsif !copying && now >= next_heartbeat
          on_wait&.call((now - started_at).to_i)
          next_heartbeat = now + 60
        end
      end

      unless wait_thread.value.success?
        reason = diagnostics.join(" ").presence || "coordinated copy helper exited unsuccessfully"
        raise StagingDeferred, "Cloud File Provider read deferred: #{reason}"
      end
    end

    unless File.file?(dest_path) && File.size(dest_path) == target_size
      raise StagingDeferred, "Coordinated cloud copy size mismatch: expected #{target_size} bytes."
    end
  rescue Errno::ENOENT => e
    raise "Swift runtime is required for coordinated File Provider reads: #{e.message}"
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
