# frozen_string_literal: true

require "rails_helper"
require "tmpdir"

RSpec.describe CanonicalTranscriptionEnqueueService do
  let(:directory) { Dir.mktmpdir("canonical-transcription-") }
  let(:bin_dir) { File.join(directory, "bin") }
  let(:transcriber) { File.join(bin_dir, "ztranscribe") }
  let(:enqueue_binary) { File.join(bin_dir, "zdots-ingest-media") }
  let(:target) do
    instance_double(
      MediaTarget,
      publication_context: "Mike hosts the series; use first person for solo reflections.",
      transcription_prompt: "Mike Hall, Ramblin' & Amblin'",
      tags: ["ramblin-amblin", "field-notes"]
    )
  end
  let(:asset) do
    instance_double(MediaAsset, video_id: "abcdefghijk", sidecar_data: {}, media_target: target)
  end

  before do
    FileUtils.mkdir_p(bin_dir)
    File.write(transcriber, "")
    File.write(enqueue_binary, "#!/bin/sh\nprintf '%s\\n' \"$@\"\nprintf 'zdots-ingest-media: ingested test\\n'\n")
    FileUtils.chmod(0o755, enqueue_binary)
    allow(PipelineConfigService).to receive(:transcription_binaries).and_return([transcriber])
  end

  after { FileUtils.remove_entry(directory) }

  it "submits canonical video URL with playlist primer and scoped tags" do
    primer = "Mike hosts the series; use first person for solo reflections.\n\nTranscription vocabulary: Mike Hall, Ramblin' & Amblin'"
    expect(Open3).to receive(:capture3).with(
      { "BUNDLE_GEMFILE" => nil, "BUNDLE_LOCKFILE" => nil, "RUBYOPT" => nil, "BUNDLE_FROZEN" => nil },
      "nice", "-n", "15", enqueue_binary,
      "https://www.youtube.com/watch?v=abcdefghijk",
      "--primer-text", primer,
      "--tags", "ramblin-amblin,field-notes",
      chdir: bin_dir
    ).and_return(["zdots-ingest-media: ingested test\n", "", double(success?: true)])
    expect(described_class.enqueue(asset)).to eq(:submitted)
  end

  it "skips simulated publication IDs" do
    allow(asset).to receive(:video_id).and_return("sim_preview")
    expect(described_class.enqueue(asset)).to eq(:missing_video_id)
  end

  it "rejects IDs outside the YouTube video ID format" do
    allow(asset).to receive(:video_id).and_return("invalid id")
    expect(described_class.enqueue(asset)).to eq(:invalid_video_id)
  end

  it "does not enqueue dry runs" do
    allow(asset).to receive(:sidecar_data).and_return({ "dry_run" => true })
    expect(described_class.enqueue(asset)).to eq(:dry_run)
  end

  it "reports the child exit status without exposing its output" do
    failed_status = instance_double(Process::Status, success?: false, exitstatus: 23)
    allow(Open3).to receive(:capture3).and_return(["", "private child output (LoadError)", failed_status])
    expect(Rails.logger).to receive(:warn).with("Canonical transcription enqueue failed (tool=zdots-ingest-media exit=23 error_class=LoadError)")

    expect(described_class.enqueue(asset)).to eq(:failed_exit_23)
  end

  it "submits directly via zdots-brain with full JSON payload when brain binary is available" do
    sbin_dir = File.join(directory, "sbin")
    FileUtils.mkdir_p(sbin_dir)
    brain_bin = File.join(sbin_dir, "zdots-brain")
    File.write(brain_bin, "#!/bin/sh\nexit 0\n")
    FileUtils.chmod(0o755, brain_bin)

    allow(asset).to receive(:title).and_return("Test Title")
    allow(asset).to receive(:duration_seconds).and_return(120)
    allow(asset).to receive(:transcript_text).and_return("Test transcript text")
    allow(asset).to receive(:transcript_vtt).and_return("WEBVTT\n\n00:00.000 --> 00:05.000\nTest transcript text")

    expect(Open3).to receive(:capture3) do |env, *cmd, opts|
      expect(env).to include("BUNDLE_GEMFILE" => nil, "BUNDLE_LOCKFILE" => nil, "RUBYOPT" => nil, "BUNDLE_FROZEN" => nil)
      expect(cmd).to eq(["nice", "-n", "15", brain_bin, "ingest-media"])
      payload = JSON.parse(opts[:stdin_data])
      expect(payload["source_id"]).to eq("abcdefghijk")
      expect(payload["title"]).to eq("Test Title")
      expect(payload["duration_sec"]).to eq(120)
      expect(payload["transcript_text"]).to eq("Test transcript text")
      expect(payload["transcript_vtt"]).to eq("WEBVTT\n\n00:00.000 --> 00:05.000\nTest transcript text")
      expect(payload["tags"]).to eq(["ramblin-amblin", "field-notes"])
      ["zdots-ingest-media: ingested test (Test Title)\n", "", double(success?: true)]
    end

    expect(described_class.enqueue(asset)).to eq(:submitted)
  end

  it "propagates W3C traceparent and OTel span IDs into zdots-brain payload and child env when tracing is active" do
    sbin_dir = File.join(directory, "sbin")
    FileUtils.mkdir_p(sbin_dir)
    brain_bin = File.join(sbin_dir, "zdots-brain")
    File.write(brain_bin, "#!/bin/sh\nexit 0\n")
    FileUtils.chmod(0o755, brain_bin)

    tracer = OpenTelemetry.tracer_provider.tracer("spec")
    tracer.in_span("panoramic.transcription.canonical_enqueue") do |span|
      expected_tid = span.context.hex_trace_id
      expected_sid = span.context.hex_span_id

      expect(Open3).to receive(:capture3) do |env, *_cmd, opts|
        expect(env["TRACEPARENT"]).to eq("00-#{expected_tid}-#{expected_sid}-01")
        expect(env["ZDOTS_TRACE_ID"]).to eq(expected_tid)
        expect(env["ZDOTS_PARENT_SPAN_ID"]).to eq(expected_sid)
        payload = JSON.parse(opts[:stdin_data])
        expect(payload["traceparent"]).to eq("00-#{expected_tid}-#{expected_sid}-01")
        expect(payload["trace_id"]).to eq(expected_tid)
        expect(payload["parent_span_id"]).to eq(expected_sid)
        ["zdots-ingest-media: ingested test\n", "", double(success?: true)]
      end

      expect(described_class.enqueue(asset)).to eq(:submitted)
    end
  end

  %w[script brain].each do |mode|
    it "isolates the #{mode} child's Bundler lockfile from the parent application" do
      original_lockfile = ENV["BUNDLE_LOCKFILE"]
      parent_lock = File.join(directory, "parent.Gemfile.lock")
      File.write(parent_lock, "parent dependency graph")
      binary = if mode == "brain"
        FileUtils.mkdir_p(File.join(directory, "sbin"))
        File.join(directory, "sbin", "zdots-brain")
      else
        enqueue_binary
      end
      File.write(File.join(File.dirname(binary), "Gemfile"), "source 'https://rubygems.org'\n")
      File.write(binary, <<~RUBY)
        #!#{RbConfig.ruby}
        require "bundler"
        File.write(Bundler::SharedHelpers.default_lockfile, "child dependency graph")
        puts "submitted"
      RUBY
      FileUtils.chmod(0o755, binary)
      ENV["BUNDLE_LOCKFILE"] = parent_lock

      expect(described_class.enqueue(asset)).to eq(:submitted)
      expect(File.read(parent_lock)).to eq("parent dependency graph")
      expect(File.read(File.join(File.dirname(binary), "Gemfile.lock"))).to eq("child dependency graph")
    ensure
      ENV["BUNDLE_LOCKFILE"] = original_lockfile
    end
  end
end
