# frozen_string_literal: true

require "rails_helper"
require "tmpdir"

RSpec.describe CanonicalTranscriptionEnqueueService do
  let(:directory) { Dir.mktmpdir("canonical-transcription-") }
  let(:transcriber) { File.join(directory, "ztranscribe") }
  let(:enqueue_binary) { File.join(directory, "zdots-ingest-media") }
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
    File.write(transcriber, "")
    File.write(enqueue_binary, "#!/bin/sh\nprintf '%s\\n' \"$@\"\nprintf 'zdots-ingest-media: ingested test\\n'\n")
    FileUtils.chmod(0o755, enqueue_binary)
    allow(PipelineConfigService).to receive(:transcription_binaries).and_return([transcriber])
  end

  after { FileUtils.remove_entry(directory) }

  it "submits canonical video URL with playlist primer and scoped tags" do
    primer = "Mike hosts the series; use first person for solo reflections.\n\nTranscription vocabulary: Mike Hall, Ramblin' & Amblin'"
    expect(Open3).to receive(:capture3).with(
      { "BUNDLE_GEMFILE" => nil, "RUBYOPT" => nil, "BUNDLE_FROZEN" => nil },
      "nice", "-n", "15", enqueue_binary,
      "https://www.youtube.com/watch?v=abcdefghijk",
      "--primer-text", primer,
      "--tags", "ramblin-amblin,field-notes",
      chdir: directory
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
    allow(Open3).to receive(:capture3).and_return(["", "private child output", failed_status])

    expect(described_class.enqueue(asset)).to eq(:failed_exit_23)
  end
end
