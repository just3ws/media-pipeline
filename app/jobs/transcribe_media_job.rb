# frozen_string_literal: true

require "fileutils"
require "open3"
require "tmpdir"

# Executes ad-hoc transcription jobs from the Cockpit Transcribe tab, recording
# Panoramic View ztranscribe.v1 gate observations and optionally archiving audio
# (.m4a) or video (.mp4) to Google Drive before purging local scratch files.
class TranscribeMediaJob < ApplicationJob
  queue_as :media_processing

  ZTRANSCRIBE_BIN = File.expand_path("~/github.com/just3ws/ztranscribe/bin/ztranscribe")
  YTDLP_BIN = ENV.fetch("YTDLP_BIN", "/opt/homebrew/bin/yt-dlp")

  def perform(transcription_job_id)
    job_record = TranscriptionJob.find(transcription_job_id)
    flow = PanoramicFlowRegistry.fetch("ztranscribe.v1")
    run = create_panoramic_run(job_record, flow)

    job_record.update!(status: "running", started_at: Time.current, panoramic_run_id: run.id, error_message: nil)
    scratch_dir = Dir.mktmpdir("ztranscribe-job-#{job_record.id}-")

    start_checkpoint = job_record.source_kind == "url" ? "transcription.canonical_ingress" : "transcription.fast_ingress"
    record_gate(run, start_checkpoint, stage: "ingress", component: "media-pipeline", outcome: "entry")
    record_gate(run, "transcription.input_routing", stage: "ingress", component: "ztranscribe", outcome: "continue",
                decision: job_record.source_kind == "url" ? "path_b_url" : "path_a_upload")

    if job_record.training_guidance.present?
      record_gate(run, "canonical_transcription.primed", stage: "ingress", component: "ztranscribe", outcome: "continue")
    end

    t0 = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    transcript_outputs = run_ztranscribe!(job_record, scratch_dir)
    raw_ms = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - t0) * 1000).round
    record_gate(run, "canonical_transcription.raw", stage: "inference", component: "ztranscribe",
                outcome: "continue", duration_ms: raw_ms)

    txt = transcript_outputs[:txt].to_s
    vtt = transcript_outputs[:vtt].to_s
    raise "ztranscribe produced empty transcript output." if txt.strip.empty? && vtt.strip.empty?

    record_gate(run, "transcription.confidence_gate", stage: "inference", component: "ztranscribe",
                outcome: "continue", decision: "verified_non_empty")

    archive_attrs = archive_if_requested(job_record, scratch_dir)
    record_gate(run, "transcription.cleaned", stage: "lexical", component: "ztranscribe", outcome: "exit")

    job_record.update!(
      status: "completed",
      completed_at: Time.current,
      transcript_text: txt,
      transcript_vtt: vtt,
      summary_md: transcript_outputs[:summary_md],
      **archive_attrs
    )
    run.update!(status: "completed", completed_at: Time.current,
                path_duration_ms: ((Time.current - run.started_at) * 1000).round)
  rescue StandardError => e
    run&.update!(status: "failed", completed_at: Time.current)
    job_record&.update!(status: "failed", completed_at: Time.current, error_message: "#{e.class}: #{e.message}")
    raise
  ensure
    FileUtils.rm_rf(scratch_dir) if scratch_dir && Dir.exist?(scratch_dir)
    if job_record&.local_scratch_path.present? && File.exist?(job_record.local_scratch_path)
      FileUtils.rm_f(job_record.local_scratch_path)
    end
  end

  private

  def create_panoramic_run(job_record, flow)
    PanoramicRun.create!(
      transcription_job: job_record,
      journey_id: SecureRandom.uuid,
      correlation_id: SecureRandom.uuid,
      workflow_id: flow.workflow_id,
      flow_id: flow.flow_id,
      contract_version: flow.contract_version,
      run_class: "operational",
      intent_id: "cockpit_transcribe",
      actor_kind: "operator",
      trigger: "cockpit_ui",
      status: "running",
      started_at: Time.current
    )
  end

  def record_gate(run, checkpoint_id, stage:, component:, outcome:, decision: nil, duration_ms: nil)
    PanoramicObservation.create!(
      panoramic_run: run,
      journey_id: run.journey_id,
      correlation_id: run.correlation_id,
      checkpoint_id: checkpoint_id,
      stage: stage,
      component: component,
      outcome: outcome,
      decision: decision,
      duration_ms: duration_ms,
      workflow_context: { "origin" => { "component" => "ztranscribe" }, "gate_history" => [] },
      observed_at: Time.current
    )
  end

  def run_ztranscribe!(job_record, scratch_dir)
    out_dir = File.join(scratch_dir, "out")
    FileUtils.mkdir_p(out_dir)

    cmd = [ZTRANSCRIBE_BIN]
    if job_record.source_kind == "url"
      cmd << job_record.source_url
    else
      wav_path = File.join(scratch_dir, "input_16k.wav")
      extract_wav16k!(job_record.local_scratch_path, wav_path)
      base = File.join(out_dir, File.basename(job_record.source_filename.to_s, ".*").parameterize.presence || "transcript")
      cmd += ["--from-wav", wav_path, "--output-base", base]
    end

    cmd += ["--out-dir", out_dir, "--profile", job_record.whisper_profile]
    cmd += ["--prompt", job_record.training_guidance] if job_record.training_guidance.present?
    cmd << "--diarize" if job_record.diarize?
    cmd += ["--summarize", "--ai-backend", "local"] if job_record.summarize?

    _out, err, status = Open3.capture3(*cmd)
    raise "ztranscribe exited #{status.exitstatus}: #{err.lines.last(5).join.strip}" unless status.success?

    txt_file = Dir.glob(File.join(out_dir, "**/*.txt")).first
    vtt_file = Dir.glob(File.join(out_dir, "**/*.vtt")).first
    sum_file = Dir.glob(File.join(out_dir, "**/*.summary.md")).first

    {
      txt: txt_file ? File.read(txt_file) : "",
      vtt: vtt_file ? File.read(vtt_file) : "",
      summary_md: sum_file ? File.read(sum_file) : nil
    }
  end

  def extract_wav16k!(source_path, wav_path)
    ffmpeg = PipelineConfigService.ffmpeg_bin
    _out, err, status = Open3.capture3(
      ffmpeg, "-hide_banner", "-loglevel", "error", "-y",
      "-i", source_path, "-vn", "-acodec", "pcm_s16le", "-ar", "16000", "-ac", "1", wav_path
    )
    raise "WAV extraction failed: #{err.lines.first.to_s.strip}" unless status.success? && File.file?(wav_path)
  end

  def archive_if_requested(job_record, scratch_dir)
    return {} if job_record.archive_mode == "none"

    media_path =
      if job_record.source_kind == "upload"
        job_record.local_scratch_path
      else
        download_media_for_archive!(job_record.source_url, scratch_dir, job_record.archive_mode)
      end

    GoogleDriveArchiveService.archive!(
      local_media_path: media_path,
      title: job_record.display_title,
      mode: job_record.archive_mode
    )
  end

  def download_media_for_archive!(url, scratch_dir, mode)
    ytdlp = File.executable?(YTDLP_BIN) ? YTDLP_BIN : "yt-dlp"
    template = File.join(scratch_dir, "archive_source.%(ext)s")
    fmt = mode == "audio_only" ? "bestaudio/best" : "bestvideo[ext=mp4]+bestaudio[ext=m4a]/best[ext=mp4]/best"
    _out, err, status = Open3.capture3(ytdlp, "-f", fmt, "--no-playlist", "-o", template, url)
    raise "yt-dlp archive download failed: #{err.lines.first.to_s.strip}" unless status.success?

    Dir.glob(File.join(scratch_dir, "archive_source.*")).first || raise("Downloaded archive file not found.")
  end
end
