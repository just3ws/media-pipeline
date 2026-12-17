# frozen_string_literal: true

require "fileutils"
require "open3"
require "tmpdir"

# Executes ad-hoc transcription jobs from the Cockpit Transcribe tab, recording
# nested, measurable Panoramic View ztranscribe.v1 ingress, gateway, egress, and
# error checkpoints, and optionally archiving audio/video to Google Drive.
class TranscribeMediaJob < ApplicationJob
  queue_as :media_processing

  ZTRANSCRIBE_BIN = File.expand_path("~/github.com/just3ws/ztranscribe/bin/ztranscribe")
  YTDLP_BIN = ENV.fetch("YTDLP_BIN", "/opt/homebrew/bin/yt-dlp")

  class InputValidationError < StandardError; end
  class TranscriptionExecutionError < StandardError; end

  def perform(transcription_job_id)
    job_record = TranscriptionJob.find(transcription_job_id)
    flow = PanoramicFlowRegistry.fetch("ztranscribe.v1")
    run = create_panoramic_run(job_record, flow)
    @gate_history = []
    @last_observed_at = run.started_at

    job_record.update!(status: "running", started_at: Time.current, panoramic_run_id: run.id, error_message: nil)
    scratch_dir = Dir.mktmpdir("ztranscribe-job-#{job_record.id}-")

    validate_input!(job_record)

    start_checkpoint = job_record.source_kind == "url" ? "transcription.canonical_ingress" : "transcription.fast_ingress"
    record_gate(run, start_checkpoint, stage: "ingress", component: "media-pipeline", outcome: "entry",
                disposition: "continued")
    record_gate(run, "transcription.input_routing", stage: "ingress", component: "ztranscribe", outcome: "continue",
                gate_id: "input_routing_gate", disposition: "continued",
                decision: job_record.source_kind == "url" ? "path_b_url" : "path_a_upload")

    if job_record.training_guidance.present?
      record_gate(run, "canonical_transcription.primed", stage: "ingress", component: "ztranscribe",
                  outcome: "continue", disposition: "continued")
    end

    t0 = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    transcript_outputs = run_ztranscribe!(job_record, scratch_dir, run_id: run.id)
    raw_ms = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - t0) * 1000).round
    record_gate(run, "canonical_transcription.raw", stage: "inference", component: "ztranscribe",
                outcome: "continue", disposition: "continued", duration_ms: raw_ms)

    txt = transcript_outputs[:txt].to_s
    vtt = transcript_outputs[:vtt].to_s
    if txt.strip.empty? && vtt.strip.empty?
      record_gate(run, "transcription.confidence_gate", stage: "inference", component: "ztranscribe",
                  gate_id: "transcription_confidence_gate", outcome: "error", disposition: "failed",
                  decision: "empty_output", reason_code: "empty_transcript")
      raise TranscriptionExecutionError, "ztranscribe produced empty transcript output."
    end

    record_gate(run, "transcription.confidence_gate", stage: "inference", component: "ztranscribe",
                gate_id: "transcription_confidence_gate", outcome: "continue", disposition: "continued",
                decision: "verified_non_empty")

    record_gate(run, "canonical_transcription.cleaned", stage: "lexical", component: "ztranscribe",
                outcome: "continue", disposition: "continued")

    if job_record.summarize? && transcript_outputs[:summary_md].present?
      record_gate(run, "canonical_transcription.distilled", stage: "distillation", component: "ztranscribe",
                  outcome: "continue", disposition: "continued")
    end

    record_gate(run, "transcription.diarization_gate", stage: "distillation", component: "ztranscribe",
                gate_id: "diarization_gate", outcome: "continue",
                disposition: job_record.diarize? ? "continued" : "skipped",
                decision: job_record.diarize? ? "diarize_enabled" : "diarize_skipped")

    archive_attrs = archive_if_requested(job_record, scratch_dir)

    record_gate(run, "canonical_transcription.complete", stage: "distillation", component: "ztranscribe",
                outcome: "exit", disposition: "continued")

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
  rescue InputValidationError => e
    if run
      record_gate(run, "transcription.input_error", stage: "ingress", component: "ztranscribe",
                  outcome: "error", disposition: "failed", reason_code: "invalid_input")
      run.update!(status: "failed", completed_at: Time.current)
    end
    job_record&.update!(status: "failed", completed_at: Time.current, error_message: "#{e.class}: #{e.message}")
    raise
  rescue StandardError => e
    if run
      record_gate(run, "transcription.stt_error", stage: "inference", component: "ztranscribe",
                  outcome: "error", disposition: "failed", reason_code: e.class.name.underscore)
      run.update!(status: "failed", completed_at: Time.current)
    end
    job_record&.update!(status: "failed", completed_at: Time.current, error_message: "#{e.class}: #{e.message}")
    raise
  ensure
    FileUtils.rm_rf(scratch_dir) if scratch_dir && Dir.exist?(scratch_dir)
    if job_record&.local_scratch_path.present? && File.exist?(job_record.local_scratch_path)
      FileUtils.rm_f(job_record.local_scratch_path)
    end
  end

  private

  def validate_input!(job_record)
    if job_record.source_kind == "upload"
      path = job_record.local_scratch_path
      raise InputValidationError, "Uploaded scratch file missing: #{path}" unless path.present? && File.file?(path)
    elsif job_record.source_url.blank?
      raise InputValidationError, "Source URL is blank."
    end
  end

  def create_panoramic_run(job_record, flow)
    PanoramicRun.create!(
      transcription_job: job_record,
      journey_id: SecureRandom.uuid,
      correlation_id: SecureRandom.uuid,
      workflow_id: flow.workflow_id,
      flow_id: flow.flow_id,
      surface_flow_id: PanoramicFlowPillar::FLOW_CATALOG.find { |entry| entry[:flow_id] == flow.flow_id }&.fetch(:flow_id),
      contract_version: flow.contract_version,
      run_class: "operational",
      intent_id: "cockpit_transcribe",
      actor_kind: "operator",
      trigger: "cockpit_ui",
      status: "running",
      started_at: Time.current
    )
  end

  def record_gate(run, checkpoint_id, stage:, component:, outcome:, disposition:, gate_id: nil,
                  decision: nil, reason_code: nil, duration_ms: nil)
    now = Time.current
    since_prev_ms = @last_observed_at ? ((now - @last_observed_at) * 1000).round : 0
    @last_observed_at = now
    @gate_history << {
      "checkpoint_id" => checkpoint_id,
      "stage" => stage,
      "outcome" => outcome,
      "disposition" => disposition,
      "gate_id" => gate_id,
      "decision" => decision
    }.compact

    PanoramicObservation.create!(
      panoramic_run: run,
      journey_id: run.journey_id,
      correlation_id: run.correlation_id,
      checkpoint_id: checkpoint_id,
      stage: stage,
      component: component,
      gate_id: gate_id,
      decision: decision,
      reason_code: reason_code,
      disposition: disposition,
      outcome: outcome,
      duration_ms: duration_ms,
      time_since_previous_ms: since_prev_ms,
      workflow_context: {
        "origin" => { "component" => "ztranscribe", "flow_id" => run.flow_id },
        "gate_history" => @gate_history.deep_dup
      },
      observed_at: now
    )
  end

  def run_ztranscribe!(job_record, scratch_dir, run_id: nil)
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

    otel_env = PanoramicTrailService.subprocess_otel_env(run_id: run_id)
    _out, err, status = otel_env.any? ? Open3.capture3(otel_env, *cmd) : Open3.capture3(*cmd)
    unless status.success?
      raise TranscriptionExecutionError, "ztranscribe exited #{status.exitstatus}: #{err.lines.last(5).join.strip}"
    end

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
    raise InputValidationError, "WAV extraction failed: #{err.lines.first.to_s.strip}" unless status.success? && File.file?(wav_path)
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
    raise TranscriptionExecutionError, "yt-dlp archive download failed: #{err.lines.first.to_s.strip}" unless status.success?

    Dir.glob(File.join(scratch_dir, "archive_source.*")).first || raise(TranscriptionExecutionError, "Downloaded archive file not found.")
  end
end
