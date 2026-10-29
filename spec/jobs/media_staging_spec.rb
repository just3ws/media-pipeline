# frozen_string_literal: true

require "rails_helper"

RSpec.describe MediaStaging do
  describe "#stage_working_file" do
    it "retries File Provider deadlock read errors instead of failing the asset" do
      Dir.mktmpdir("media_staging_deadlock") do |root|
        source_path = File.join(root, "recording.mp4")
        dest_path = File.join(root, "staging", "recording.mp4")
        File.binwrite(source_path, "on-demand source bytes")
        FileUtils.mkdir_p(File.dirname(dest_path))
        stager = Class.new { include MediaStaging }.new
        source_open_attempts = 0

        allow(File).to receive(:open).and_wrap_original do |original, path, *args, &block|
          if path == source_path && args == ["rb"] && source_open_attempts.zero?
            source_open_attempts += 1
            raise IOError, "Resource deadlock avoided - read"
          end

          original.call(path, *args, &block)
        end
        allow(stager).to receive(:sleep)

        stager.send(:stream_cloud_file, source_path, dest_path, File.size(source_path))

        expect(File.binread(dest_path)).to eq("on-demand source bytes")
        expect(source_open_attempts).to eq(1)
      end
    end

    it "copies files reached through the cloud-backed local ingress symlink into lane staging" do
      Dir.mktmpdir("media_staging_symlink") do |root|
        cloud_root = File.join(root, "drive", "ai", "media-pipeline")
        local_root = File.join(root, "ai", "media-pipeline")
        local_base = File.join(local_root, "whoistechcmty")
        source_dir = File.join(cloud_root, "whoistechcmty", "ramblin-amblin", "pending")
        FileUtils.mkdir_p(source_dir)
        FileUtils.mkdir_p(File.dirname(local_root))
        File.symlink(cloud_root, local_root)

        source_path = File.join(local_base, "ramblin-amblin", "pending", "recording.mp4")
        File.binwrite(source_path, "cloud-backed media")
        stale_path = File.join(root, "staging", "publish", "orphaned.mp4")
        FileUtils.mkdir_p(File.dirname(stale_path))
        File.binwrite(stale_path, "orphaned partial")

        allow(PipelineConfigService).to receive_messages(
          local_root: local_root,
          local_base: local_base,
          staging_dir: File.join(root, "staging"),
          safety_floor_bytes: 0
        )

        stager = Class.new { include MediaStaging }.new
        staged_path = stager.send(:stage_working_file, source_path, lane: :publish, asset_id: 17)

        expect(staged_path).to eq(File.join(root, "staging", "publish", "17", "recording.mp4"))
        expect(staged_path).not_to eq(source_path)
        expect(File.binread(staged_path)).to eq("cloud-backed media")
        expect(File.exist?(stale_path)).to be(false)

        # Simulate a worker exit after staging: the OS drops its lock, leaving an orphan.
        stager.send(:release_lane_staging_lock!)
        second_source_path = File.join(local_base, "another-series", "pending", "recording.mp4")
        FileUtils.mkdir_p(File.dirname(second_source_path))
        File.binwrite(second_source_path, "new cloud material")
        second_stager = Class.new { include MediaStaging }.new
        second_staged_path = second_stager.send(:stage_working_file, second_source_path, lane: :publish, asset_id: 18)

        expect(second_staged_path).to eq(File.join(root, "staging", "publish", "18", "recording.mp4"))
        expect(File.binread(second_staged_path)).to eq("new cloud material")
        expect(File.exist?(staged_path)).to be(false)

        second_stager.send(:release_working_file, double(file_path: second_source_path), second_staged_path)
      end
    end

    it "leaves files in a non-symlinked local ingress root in place" do
      Dir.mktmpdir("media_staging_local") do |root|
        local_root = File.join(root, "media-pipeline")
        local_base = File.join(local_root, "whoistechcmty")
        FileUtils.mkdir_p(local_base)
        source_path = File.join(local_base, "recording.mp4")
        File.binwrite(source_path, "local media")

        allow(PipelineConfigService).to receive_messages(
          local_root: local_root,
          local_base: local_base
        )

        stager = Class.new { include MediaStaging }.new

        expect(stager.send(:stage_working_file, source_path, lane: :publish)).to eq(source_path)
      end
    end

    it "defers when another job holds the lane staging lock" do
      Dir.mktmpdir("media_staging_locked") do |root|
        cloud_root = File.join(root, "drive", "ai", "media-pipeline")
        local_root = File.join(root, "ai", "media-pipeline")
        local_base = File.join(local_root, "whoistechcmty")
        FileUtils.mkdir_p(File.join(cloud_root, "whoistechcmty", "series", "pending"))
        FileUtils.mkdir_p(File.dirname(local_root))
        File.symlink(cloud_root, local_root)
        source_path = File.join(local_base, "series", "pending", "recording.mp4")
        File.binwrite(source_path, "cloud-backed media")
        staging_dir = File.join(root, "staging")
        lane_dir = File.join(staging_dir, "publish")
        FileUtils.mkdir_p(lane_dir)

        allow(PipelineConfigService).to receive_messages(
          local_root: local_root,
          local_base: local_base,
          staging_dir: staging_dir,
          safety_floor_bytes: 0
        )

        lock_file = File.open(File.join(lane_dir, ".staging.lock"), File::RDWR | File::CREAT, 0o600)
        lock_file.flock(File::LOCK_EX | File::LOCK_NB)
        stager = Class.new { include MediaStaging }.new

        expect do
          stager.send(:stage_working_file, source_path, lane: :publish)
        end.to raise_error(MediaStaging::StagingDeferred, /active job owns the publish staging slot/)
      ensure
        lock_file&.close
      end
    end
  end
end
