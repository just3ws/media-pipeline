# frozen_string_literal: true

require "rails_helper"

RSpec.describe TranscribeMediaJob do
  it "records Panoramic ztranscribe.v1 gates and saves transcript output" do
    job_record = TranscriptionJob.create!(
      source_kind: "url",
      source_url: "https://www.youtube.com/watch?v=test123",
      title: "Seeing Through the Net",
      training_guidance: "Alan Watts, Vedanta",
      whisper_profile: "standard",
      archive_mode: "none"
    )

    allow(Open3).to receive(:capture3) do |*cmd|
      out_idx = cmd.index("--out-dir")
      out_dir = cmd[out_idx + 1]
      File.write(File.join(out_dir, "test123.txt"), "You cannot see your own eyes.")
      File.write(File.join(out_dir, "test123.vtt"), "WEBVTT\n\n00:00:00.000 --> 00:00:02.000\nYou cannot see your own eyes.\n")
      ["", "", instance_double(Process::Status, success?: true)]
    end

    described_class.perform_now(job_record.id)
    job_record.reload

    expect(job_record.status).to eq("completed")
    expect(job_record.transcript_text).to include("You cannot see your own eyes.")
    expect(job_record.panoramic_run_id).to be_present
    expect(job_record.panoramic_observations.pluck(:checkpoint_id)).to include(
      "transcription.canonical_ingress",
      "transcription.input_routing",
      "canonical_transcription.primed",
      "canonical_transcription.raw",
      "transcription.confidence_gate",
      "transcription.cleaned"
    )
  end
end
