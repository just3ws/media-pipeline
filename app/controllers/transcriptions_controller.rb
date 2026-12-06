# frozen_string_literal: true

require "fileutils"

class TranscriptionsController < ApplicationController
  def index
    jobs = TranscriptionJob.recent_first.limit(25)
    render json: { jobs: jobs.map { |j| serialize_job(j) } }
  end

  def preflight
    if params[:file].present?
      result = TranscriptionPreflightService.preflight(file_path: params[:file].tempfile.path)
    elsif params[:source_url].present?
      result = TranscriptionPreflightService.preflight(source_url: params[:source_url].to_s.strip)
    elsif params[:description].present?
      result = TranscriptionPreflightService.suggest_from_description(
        title: params[:title].to_s,
        description: params[:description].to_s
      ).merge(title: params[:title].to_s, description: params[:description].to_s)
    else
      return render json: { error: "Provide a YouTube URL, media file, or description." }, status: :unprocessable_entity
    end

    render json: result
  rescue StandardError => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  def create
    attrs = build_create_attrs
    job_record = TranscriptionJob.new(attrs)
    if job_record.save
      TranscribeMediaJob.perform_later(job_record.id)
      render json: { job: serialize_job(job_record) }, status: :created
    else
      render json: { error: job_record.errors.full_messages.to_sentence }, status: :unprocessable_entity
    end
  rescue StandardError => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  def show
    job_record = TranscriptionJob.find(params[:id])
    render json: { job: serialize_job(job_record, include_transcript: true) }
  end

  def update
    job_record = TranscriptionJob.find(params[:id])
    updates = {}
    updates[:transcript_text] = params[:transcript_text] if params.key?(:transcript_text)
    updates[:tags] = parse_tags(params[:tags]) if params.key?(:tags)
    updates[:title] = params[:title] if params.key?(:title)
    job_record.update!(updates)
    render json: { job: serialize_job(job_record, include_transcript: true) }
  end

  private

  def build_create_attrs
    uploaded = params[:file]
    source_kind = uploaded.present? ? "upload" : "url"
    scratch_path = uploaded.present? ? save_temp_upload(uploaded) : nil

    {
      source_kind: source_kind,
      source_url: source_kind == "url" ? params[:source_url].to_s.strip : nil,
      source_filename: uploaded.present? ? uploaded.original_filename : nil,
      local_scratch_path: scratch_path,
      title: params[:title].presence,
      fetched_description: params[:fetched_description].presence,
      training_guidance: params[:training_guidance].presence,
      tags: parse_tags(params[:tags]),
      whisper_profile: params[:whisper_profile].presence || "max-accuracy",
      diarize: ActiveModel::Type::Boolean.new.cast(params[:diarize]) || false,
      summarize: ActiveModel::Type::Boolean.new.cast(params[:summarize]) || false,
      archive_mode: params[:archive_mode].presence || "none"
    }
  end

  def save_temp_upload(uploaded)
    dir = Rails.root.join("tmp", "transcription_uploads")
    FileUtils.mkdir_p(dir)
    safe_name = "#{SecureRandom.hex(6)}_#{File.basename(uploaded.original_filename.to_s).gsub(/[^A-Za-z0-9._-]/, "_")}"
    dest = dir.join(safe_name).to_s
    FileUtils.cp(uploaded.tempfile.path, dest)
    dest
  end

  def parse_tags(raw)
    case raw
    when Array then raw.map { |t| t.to_s.strip }.reject(&:empty?).uniq
    when String then raw.split(",").map(&:strip).reject(&:empty?).uniq
    else []
    end
  end

  def serialize_job(job_record, include_transcript: false)
    gates = job_record.panoramic_observations.map do |obs|
      {
        checkpoint_id: obs.checkpoint_id,
        stage: obs.stage,
        outcome: obs.outcome,
        decision: obs.decision,
        duration_ms: obs.duration_ms,
        observed_at: obs.observed_at&.iso8601
      }
    end

    payload = {
      id: job_record.id,
      source_kind: job_record.source_kind,
      source_url: job_record.source_url,
      source_filename: job_record.source_filename,
      title: job_record.display_title,
      status: job_record.status,
      whisper_profile: job_record.whisper_profile,
      diarize: job_record.diarize,
      summarize: job_record.summarize,
      archive_mode: job_record.archive_mode,
      tags: job_record.tags,
      drive_audio_url: job_record.drive_audio_url,
      drive_video_url: job_record.drive_video_url,
      panoramic_run_id: job_record.panoramic_run_id,
      gates: gates,
      error_message: job_record.error_message,
      created_at: job_record.created_at&.iso8601,
      completed_at: job_record.completed_at&.iso8601
    }
    if include_transcript
      payload[:fetched_description] = job_record.fetched_description
      payload[:training_guidance] = job_record.training_guidance
      payload[:transcript_text] = job_record.transcript_text
      payload[:transcript_vtt] = job_record.transcript_vtt
      payload[:summary_md] = job_record.summary_md
    end
    payload
  end
end
