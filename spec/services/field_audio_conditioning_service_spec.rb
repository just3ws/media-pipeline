# frozen_string_literal: true

require "rails_helper"
require "tmpdir"

RSpec.describe FieldAudioConditioningService do
  let(:tmpdir) { Dir.mktmpdir("field-audio-conditioning-") }
  let(:working_file) { File.join(tmpdir, "VID_20261120_064201.mp4") }
  let(:target) { instance_double(MediaTarget, slug: "ramblin-amblin") }
  let(:asset) { instance_double(MediaAsset, id: 467, youtube_upload_session_url: nil) }

  before do
    File.write(working_file, "original-bytes")
  end

  after do
    FileUtils.remove_entry(tmpdir)
  end

  it "conditions an opted-in target into a derived copy using lossless video copy and broadcast_level preset" do
    derived_path = File.join(tmpdir, "VID_20261120_064201.conditioned.mp4")
    expect(Open3).to receive(:capture3) do |*cmd|
      expect(cmd).to include("-c:v", "copy", "-af", described_class::PRESETS.fetch("broadcast_level"), derived_path)
      File.write(derived_path, "conditioned-bytes")
      ["", "", instance_double(Process::Status, success?: true)]
    end

    result = described_class.prepare_upload_copy(
      asset: asset, target: target, working_file: working_file, ffmpeg_bin: "/usr/bin/ffmpeg"
    )

    expect(result.applied).to be(true)
    expect(result.preset).to eq("broadcast_level")
    expect(result.path).to eq(derived_path)
    expect(File.read(working_file)).to eq("original-bytes")
  end

  it "supports the gentle_smooth alternative preset via environment variable" do
    derived_path = File.join(tmpdir, "VID_20261120_064201.conditioned.mp4")
    allow(ENV).to receive(:fetch).and_call_original
    allow(ENV).to receive(:fetch).with("AUDIO_CONDITIONING_PRESET", "broadcast_level").and_return("gentle_smooth")

    expect(Open3).to receive(:capture3) do |*cmd|
      expect(cmd).to include("-af", described_class::PRESETS.fetch("gentle_smooth"))
      File.write(derived_path, "conditioned-bytes")
      ["", "", instance_double(Process::Status, success?: true)]
    end

    result = described_class.prepare_upload_copy(
      asset: asset, target: target, working_file: working_file, ffmpeg_bin: "/usr/bin/ffmpeg"
    )

    expect(result.applied).to be(true)
    expect(result.preset).to eq("gentle_smooth")
  end

  it "skips targets not opted in (preserving dehum forensic routing and AI episode normalization)" do
    other_target = instance_double(MediaTarget, slug: "the-sound-above")
    expect(Open3).not_to receive(:capture3)

    result = described_class.prepare_upload_copy(
      asset: asset, target: other_target, working_file: working_file, ffmpeg_bin: "/usr/bin/ffmpeg"
    )

    expect(result.applied).to be(false)
    expect(result.reason).to eq("target_not_opted_in")
    expect(result.path).to eq(working_file)
  end

  it "skips when resuming an existing YouTube upload session" do
    resuming_asset = instance_double(MediaAsset, id: 446, youtube_upload_session_url: "https://upload.example/session")
    expect(Open3).not_to receive(:capture3)

    result = described_class.prepare_upload_copy(
      asset: resuming_asset, target: target, working_file: working_file, ffmpeg_bin: "/usr/bin/ffmpeg"
    )

    expect(result.applied).to be(false)
    expect(result.reason).to eq("resuming_upload_session")
    expect(result.path).to eq(working_file)
  end

  it "skips when audio bypass is active" do
    expect(Open3).not_to receive(:capture3)

    result = described_class.prepare_upload_copy(
      asset: asset, target: target, working_file: working_file, audio_bypassed: true, ffmpeg_bin: "/usr/bin/ffmpeg"
    )

    expect(result.applied).to be(false)
    expect(result.reason).to eq("audio_bypassed")
    expect(result.path).to eq(working_file)
  end

  it "falls back safely to the raw working copy and cleans up partial output on FFmpeg failure" do
    derived_path = File.join(tmpdir, "VID_20261120_064201.conditioned.mp4")
    allow(Open3).to receive(:capture3) do
      File.write(derived_path, "partial")
      ["", "Invalid data found when processing input\n", instance_double(Process::Status, success?: false)]
    end

    result = described_class.prepare_upload_copy(
      asset: asset, target: target, working_file: working_file, ffmpeg_bin: "/usr/bin/ffmpeg"
    )

    expect(result.applied).to be(false)
    expect(result.reason).to eq("ffmpeg_failed")
    expect(result.path).to eq(working_file)
    expect(File.exist?(derived_path)).to be(false)
  end
end
