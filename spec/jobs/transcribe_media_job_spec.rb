# frozen_string_literal: true

require "rails_helper"

RSpec.describe TranscribeMediaJob do
  it "records nested Panoramic ztranscribe.v1 ingress, gateway, and egress checkpoints" do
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

    observations = job_record.panoramic_observations
    expect(observations.pluck(:checkpoint_id)).to eq(%w[
      transcription.canonical_ingress
      transcription.input_routing
      canonical_transcription.primed
      canonical_transcription.raw
      transcription.confidence_gate
      canonical_transcription.cleaned
      transcription.diarization_gate
      canonical_transcription.complete
    ])

    last_obs = observations.last
    expect(last_obs.outcome).to eq("exit")
    expect(last_obs.time_since_previous_ms).not_to be_nil
    expect(last_obs.workflow_context["gate_history"].size).to eq(8)
  end

  it "captures transcription.input_error when an uploaded scratch file is missing" do
    job_record = TranscriptionJob.create!(
      source_kind: "upload",
      source_filename: "missing.mp4",
      local_scratch_path: "/tmp/nonexistent-ztranscribe-file.mp4",
      whisper_profile: "light",
      archive_mode: "none"
    )

    expect { described_class.perform_now(job_record.id) }.to raise_error(TranscribeMediaJob::InputValidationError)
    job_record.reload
    expect(job_record.status).to eq("failed")
    expect(job_record.panoramic_observations.pluck(:checkpoint_id)).to include("transcription.input_error")
  end

  it "captures transcription.stt_error when ztranscribe fails" do
    job_record = TranscriptionJob.create!(
      source_kind: "url",
      source_url: "https://www.youtube.com/watch?v=broken",
      whisper_profile: "light",
      archive_mode: "none"
    )

    allow(Open3).to receive(:capture3).and_return(["", "whisper metal OOM", instance_double(Process::Status, success?: false, exitstatus: 1)])

    expect { described_class.perform_now(job_record.id) }.to raise_error(TranscribeMediaJob::TranscriptionExecutionError)
    job_record.reload
    expect(job_record.status).to eq("failed")
    expect(job_record.panoramic_observations.pluck(:checkpoint_id)).to include("transcription.stt_error")
  end
end
