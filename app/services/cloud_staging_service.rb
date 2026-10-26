# frozen_string_literal: true

require "fileutils"

class CloudStagingService
  LOCAL_BASE = File.expand_path("~/ai/media-pipeline/whoistechcmty")

  def self.sync_candidates(limit: 1, dry_run: false)
    staged = []
    intake_pattern = File.join(PipelineConfigService.cloud_root_pattern, PipelineConfigService.channel_dir)
    cloud_base = Dir.glob(intake_pattern).first
    return [] unless cloud_base && Dir.exist?(cloud_base)

    MediaTarget.find_each do |target|
      cloud_pending = File.join(cloud_base, target.slug, "pending")
      next unless Dir.exist?(cloud_pending)

      local_pending = File.join(PipelineConfigService.local_base, target.slug, "pending")
      FileUtils.mkdir_p(local_pending) unless dry_run

      unless dry_run
        Dir.glob(File.join(cloud_pending, "*.{state.json,error.log}")).each do |sidecar|
          FileUtils.rm_f(sidecar) rescue nil
        end
      end

      candidates = []
      Dir.glob(File.join(cloud_pending, "*.{mp4,mov,m4v,mkv}")).each do |src_path|
        fname = File.basename(src_path)
        next if IntakeQuarantineService.corrupt_reason(src_path)

        asset = MediaAsset.find_by(media_target: target, filename: fname)
        if asset&.processed?
          unless dry_run
            cloud_proc_dir = File.join(cloud_base, target.slug, "processed", Time.current.strftime("%Y-%m"))
            FileUtils.mkdir_p(cloud_proc_dir) rescue nil
            proc_dest = File.join(cloud_proc_dir, fname)
            if File.exist?(proc_dest) && File.size(proc_dest) == File.size(src_path)
              FileUtils.rm_f(src_path) rescue nil
            else
              FileUtils.mv(src_path, proc_dest) rescue nil
            end
          end
          next
        end

        # Skip if already registered in database as processing or blocked
        next if asset && (asset.processing? || asset.blocked?)

        dst_path = File.join(local_pending, fname)
        next if File.exist?(dst_path) && File.size(dst_path) == File.size(src_path)

        age = ScanIntakeQueuesJob.new.send(:file_age_timestamp, src_path)
        candidates << [src_path, dst_path, File.size(src_path), age]
      end

      # FIFO sort by recording timestamp
      candidates.sort_by { |_s, _d, _sz, age| age }.first(limit).each do |src_path, dst_path, size, age|
        if dry_run
          staged << { filename: File.basename(src_path), target: target.slug, size_bytes: size, age: age, dry_run: true }
        elsif system("/bin/cp", src_path, dst_path) && File.exist?(dst_path) && File.size(dst_path) == size
          staged << { filename: File.basename(src_path), target: target.slug, size_bytes: size, age: age, dry_run: false }
        end
      end
    end

    staged
  end
end
