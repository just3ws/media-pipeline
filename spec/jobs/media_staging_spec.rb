# frozen_string_literal: true

require "rails_helper"

RSpec.describe MediaStaging do
  describe "#stage_working_file" do
    it "reserves room for the staged source above the disk safety floor" do
      Dir.mktmpdir("media_staging_capacity") do |root|
        cloud_root = File.join(root, "drive", "ai", "media-pipeline")
        local_root = File.join(root, "ai", "media-pipeline")
        local_base = File.join(local_root, "whoistechcmty")
        source_dir = File.join(cloud_root, "whoistechcmty", "series", "pending")
        FileUtils.mkdir_p(source_dir)
        FileUtils.mkdir_p(File.dirname(local_root))
        File.symlink(cloud_root, local_root)
        source_path = File.join(local_base, "series", "pending", "recording.mp4")
        File.binwrite(source_path, "fixture media bytes")
        staging_dir = File.join(root, "staging")

        allow(PipelineConfigService).to receive_messages(
          local_root: local_root,
          local_base: local_base,
          staging_dir: staging_dir,
          safety_floor_bytes: 100
        )

        stager = Class.new { include MediaStaging }.new
        allow(stager).to receive(:available_disk_space_bytes).and_return(110)

        expect do
          stager.send(:stage_working_file, source_path, lane: :publish, asset_id: 17)
        end.to raise_error(MediaStaging::StagingDeferred, /safety floor/i)
        expect(File).not_to exist(File.join(staging_dir, "publish", "17", "recording.mp4"))
      end
    end

    it "copies the coordinated source and reports copied byte progress" do
      skip "NSFileCoordinator integration requires macOS" unless RUBY_PLATFORM.include?("darwin")

      Dir.mktmpdir("media_staging_deadlock") do |root|
        source_path = File.join(root, "recording.mp4")
        dest_path = File.join(root, "staging", "recording.mp4")
        File.binwrite(source_path, "on-demand source bytes")
        FileUtils.mkdir_p(File.dirname(dest_path))
        stager = Class.new { include MediaStaging }.new
        progress = []

        stager.send(:stream_cloud_file, source_path, dest_path, File.size(source_path),
          on_progress: ->(bytes, total) { progress << [bytes, total] })

        expect(File.binread(dest_path)).to eq("on-demand source bytes")
        expect(progress).to include([File.size(source_path), File.size(source_path)])
      end
    end

    it "clamps the wait timeout when the hydration heartbeat has elapsed" do
      Dir.mktmpdir("media_staging_heartbeat") do |root|
        source_path = File.join(root, "recording.mp4")
        dest_path = File.join(root, "staging", "recording.mp4")
        FileUtils.mkdir_p(File.dirname(dest_path))
        File.binwrite(dest_path, "complete")
        reader, writer = IO.pipe
        writer.write("complete\t8\n")
        writer.close
        stdin = double("stdin", close: nil)
        wait_thread = double("wait thread", value: double(success?: true))
        stager = Class.new { include MediaStaging }.new
        timeouts = []

        allow(Open3).to receive(:popen2e).and_yield(stdin, reader, wait_thread)
        allow(Process).to receive(:clock_gettime).with(Process::CLOCK_MONOTONIC).and_return(0.0, 60.1, 60.2)
        allow(IO).to receive(:select).and_wrap_original do |original, *arguments|
          timeouts << arguments.fetch(3)
          original.call(*arguments)
        end

        stager.send(:stream_cloud_file, source_path, dest_path, 8)

        expect(timeouts).to all(be >= 0)
      ensure
        reader&.close unless reader&.closed?
      end
    end

    it "copies files reached through the cloud-backed local ingress symlink into lane staging" do
      skip "NSFileCoordinator integration requires macOS" unless RUBY_PLATFORM.include?("darwin")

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
