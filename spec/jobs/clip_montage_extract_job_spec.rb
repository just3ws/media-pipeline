# frozen_string_literal: true

require "rails_helper"
require "tmpdir"

RSpec.describe ClipMontageExtractJob, type: :job do
  let(:tmpdir) { Dir.mktmpdir("clip-montage-job-") }
  let(:queue_dir) { File.join(tmpdir, "queue") }
  let(:completed_dir) { File.join(tmpdir, "completed") }

  before { FileUtils.mkdir_p(queue_dir) }
  after { FileUtils.remove_entry(tmpdir) }

  it "returns nil cleanly when the queue directory is empty" do
    expect(ClipMontageBuilderService).not_to receive(:build)
    expect(described_class.perform_now(queue_dir: queue_dir, completed_dir: completed_dir)).to be_nil
  end

  it "extracts the first queued manifest in alphabetical order and archives it to completed" do
    first_manifest = File.join(queue_dir, "01-first.yml")
    second_manifest = File.join(queue_dir, "02-second.yml")
    File.write(first_manifest, "title: First\ntarget_slug: ramblin-amblin\nclips:\n  - asset_id: 277\n    start: 0\n    end: 10\n")
    File.write(second_manifest, "title: Second\ntarget_slug: ramblin-amblin\nclips:\n  - asset_id: 278\n    start: 0\n    end: 10\n")

    fake_result = ClipMontageBuilderService::Result.new(
      output_path: "/tmp/first.mp4",
      ass_path: "/tmp/first.ass",
      vtt_path: "/tmp/first.vtt",
      manifest_path: "/tmp/manifest_result.json",
      keyframes: [],
      duration_seconds: 10.0,
      sha256: "a" * 64,
      loudness: {},
      staged_path: "/tmp/staged/first.mp4"
    )

    expect(ClipMontageBuilderService).to receive(:build)
      .with(hash_including("title" => "First"), stage: true)
      .and_return(fake_result)

    result = described_class.perform_now(queue_dir: queue_dir, completed_dir: completed_dir, stage: true)

    expect(result).to eq(fake_result)
    expect(File.exist?(first_manifest)).to be(false)
    expect(File.exist?(second_manifest)).to be(true)
    expect(Dir.glob(File.join(completed_dir, "*_01-first.yml")).length).to eq(1)
  end

  it "catches StagingDeferred and retains the manifest in queue without failing" do
    manifest = File.join(queue_dir, "01-deferred.yml")
    File.write(manifest, "title: Deferred\ntarget_slug: ramblin-amblin\nclips:\n  - asset_id: 277\n    start: 0\n    end: 10\n")

    expect(ClipMontageBuilderService).to receive(:build)
      .and_raise(MediaStaging::StagingDeferred, "Cloud File Provider read deferred")

    expect(described_class.perform_now(queue_dir: queue_dir, completed_dir: completed_dir, stage: true)).to be_nil
    expect(File.exist?(manifest)).to be(true)
    expect(Dir.glob(File.join(completed_dir, "*")).length).to eq(0)
  end

  it "alternates across target_slugs relative to the last completed manifest" do
    FileUtils.mkdir_p(completed_dir)
    File.write(
      File.join(completed_dir, "20261207T110208Z_prev.yml"),
      "title: Prev\ntarget_slug: ramblin-amblin\nclips:\n  - asset_id: 277\n    start: 0\n    end: 10\n"
    )
    ramblin = File.join(queue_dir, "01-ramblin.yml")
    sound = File.join(queue_dir, "02-sound-above.yml")
    File.write(ramblin, "title: Ramblin\ntarget_slug: ramblin-amblin\nclips:\n  - asset_id: 277\n    start: 0\n    end: 10\n")
    File.write(sound, "title: SoundAbove\ntarget_slug: the-sound-above\nclips:\n  - asset_id: 551\n    start: 0\n    end: 10\n")

    fake_result = ClipMontageBuilderService::Result.new(
      output_path: "/tmp/sa.mp4",
      ass_path: "/tmp/sa.ass",
      vtt_path: "/tmp/sa.vtt",
      manifest_path: "/tmp/sa.json",
      keyframes: [],
      duration_seconds: 10.0,
      sha256: "b" * 64,
      loudness: {},
      staged_path: nil
    )

    expect(ClipMontageBuilderService).to receive(:build)
      .with(hash_including("title" => "SoundAbove"), stage: true)
      .and_return(fake_result)

    described_class.perform_now(queue_dir: queue_dir, completed_dir: completed_dir, stage: true)
    expect(File.exist?(ramblin)).to be(true)
    expect(File.exist?(sound)).to be(false)
  end
end
