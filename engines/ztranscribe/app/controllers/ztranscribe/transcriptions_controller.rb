# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "open3"

module Ztranscribe
  class TranscriptionsController < ApplicationController
    before_action :load_source, only: %i[
      show learn_term triage_doubts save_distilled promote
      cancel retry update_primer map_speaker extract_moment purge
    ]

    def index
      @source_query = params[:source_id].to_s.strip
      scope = MediaSource.includes(:pipeline_runs).order(created_at: :desc)
      scope = scope.where(source_id: @source_query) if @source_query.present?
      @sources = scope.limit(100).to_a
      @running = @sources.any?(&:in_flight?) && params[:live] != "0"
      @active_jobs = Job.where(type: %w[ingest_media transcribe_chunk embed])
                        .where.not(status: %w[completed failed dead])
                        .count
      @pending_jobs = Job.where(type: %w[ingest_media transcribe_chunk embed], status: "pending").count
      @running_jobs = Job.where(type: %w[ingest_media transcribe_chunk embed], status: "running").count
      @subsystem_health = safe_subsystem_health
    rescue ActiveRecord::ConnectionNotEstablished, ActiveRecord::StatementInvalid, PG::Error => e
      @db_error = e.message
      @sources = []
      @running = false
      @active_jobs = nil
      @subsystem_health = safe_subsystem_health
    end

    def create_known_term
      canonical = params[:canonical].to_s.strip
      heard = params[:heard].to_s.strip
      if canonical.blank?
        flash[:alert] = "Enter the preferred spelling or phrase."
        return redirect_to transcriptions_path
      end

      category = KnownTerm::CATEGORIES.include?(params[:category]) ? params[:category] : "jargon"
      tags = params[:tags].to_s.split(",").map(&:strip).reject(&:empty?)
      KnownTerm.learn(canonical: canonical, category: category, heard: heard.presence, tags: tags)
      flash[:notice] = "Saved #{canonical} to Known Terms."
      redirect_to transcriptions_path
    end

    def show_by_source
      source_id = params[:source_id].to_s.strip
      source = MediaSource.where(source_id: source_id).order(created_at: :desc).first
      return redirect_to transcription_path(source.id) if source

      url = source_id.match?(/\A[a-zA-Z0-9_-]{6,}\z/) ? "https://youtu.be/#{source_id}" : nil
      redirect_to transcriptions_path(
        source_id: source_id,
        url: url,
        primer_text: params[:primer_text],
        tags: params[:tags]
      )
    end

    def create
      url = params[:url].to_s.strip
      unless url.match?(%r{\Ahttps?://}i)
        flash[:alert] = "Enter a valid http(s) URL."
        return redirect_to transcriptions_path
      end

      info = capture_metadata(url)
      return redirect_to transcriptions_path unless info

      src = upsert_source(info)
      source_updates = {}
      source_updates[:primer_text] = params[:primer_text].to_s.strip if params[:primer_text].present?
      source_tags = params[:tags].to_s.split(",").map(&:strip).reject(&:empty?).uniq
      source_updates[:tags] = source_tags if source_tags.any?
      src.update!(source_updates) if source_updates.any?

      Job.enqueue_idempotent!(
        type: "ingest_media",
        payload: { "media_source_id" => src.id, "profile" => "standard" },
        priority: 10,
        fingerprint: Digest::MD5.hexdigest("ingest_media-#{src.id}")
      )
      flash[:notice] = "Queued for transcription: #{info["title"].presence || url}"
      redirect_to transcription_path(src.id)
    end

    def show
      @runs = @source.pipeline_runs
                     .select { |r| r.chunk_index.nil? }
                     .sort_by { |r| MediaSource::STAGE_ORDER.index(r.stage) || 99 }

      @stage = MediaSource::STAGE_ORDER.include?(params[:stage]) ? params[:stage] : "raw"
      run = @runs.find { |r| r.stage == @stage }
      @stage_status = run&.status || "pending"
      @stage_text = run&.status == "done" ? read_artifact(run) : nil
      @stage_corrections = (@stage == "cleaned" && run&.run_params) ? Array(run.run_params["corrections"]) : []
      @running = @source.in_flight? && params[:live] != "0"
      @source_jobs = source_jobs(@source.id).order(created_at: :desc).limit(10).to_a
      @correlations = @source.panoramic_correlations.order(created_at: :desc).limit(10).to_a
      @pipeline_error = pipeline_error
      @error_log = (params[:debug] && @pipeline_error) ? worker_log_tail(@pipeline_error[:id]) : nil
      @doubts = []
      @transcript_segments = []
      load_doubts

      timeline_run = @runs.find { |r| r.stage == "timeline" && r.status == "done" }
      if (timeline_raw = timeline_run&.read_artifact)
        @timeline = JSON.parse(timeline_raw) rescue nil
      end
    end

    def learn_term
      heard = params[:heard].to_s.strip
      canonical = params[:canonical].to_s.strip.presence || heard
      category = KnownTerm::CATEGORIES.include?(params[:category]) ? params[:category] : "jargon"
      tags = params[:tags].to_s.split(",").map(&:strip).reject(&:empty?)
      KnownTerm.learn(canonical: canonical, category: category, heard: heard, tags: tags) if canonical.present?

      redirect_to transcription_path(@source.id, stage: params[:stage].presence || "raw")
    end

    def triage_doubts
      raw = @source.pipeline_runs.find { |r| r.stage == "raw" && r.status == "done" }
      json = raw&.artifact_path&.sub(/\.txt\z/, ".json")
      unless json && File.file?(json)
        flash[:alert] = "No raw transcript available to triage."
        return redirect_to transcription_path(@source.id)
      end

      doubts = DoubtDetector.new(json, KnownTerm.known_forms).doubts
      suggestions = DoubtTriage.new(@source, doubts).analyze
      if suggestions.empty?
        flash[:alert] = "AI triage produced nothing (local model unavailable, or no doubts to analyze)."
        return redirect_to transcription_path(@source.id)
      end

      fixed = kept = 0
      suggestions.select(&:auto?).each do |s|
        if s.fix?
          KnownTerm.learn(canonical: s.canonical, category: s.effective_category, heard: s.heard, source: "ai-triage")
          fixed += 1
        else
          KnownTerm.learn(canonical: s.heard, category: s.effective_category, source: "ai-triage")
          kept += 1
        end
      end

      applied = fixed + kept
      flash[:notice] = "AI triage on #{suggestions.size} doubt#{"s" unless suggestions.size == 1}: " \
                       "resolved #{applied} (#{fixed} corrected, #{kept} confirmed) from the video's context. " \
                       "#{doubts.size - applied} left for your review."
      redirect_to transcription_path(@source.id)
    end

    def save_distilled
      run = @source.pipeline_runs.find { |r| r.stage == "distilled" }
      return render(plain: "No distilled stage to edit", status: :unprocessable_entity) unless run&.artifact_path

      text = params[:content].to_s
      File.write(run.artifact_path, text)
      run.update!(content_hash: Digest::SHA256.hexdigest(text))

      downstream = MediaSource::STAGE_ORDER.drop(MediaSource::STAGE_ORDER.index("distilled") + 1)
      PipelineRun.where(media_source_id: @source.id, stage: downstream).delete_all

      redirect_to transcription_path(@source.id, stage: "distilled")
    end

    def promote
      distilled = @source.pipeline_runs.find { |r| r.stage == "distilled" && r.status == "done" }
      content = distilled&.read_artifact
      unless content
        return render(plain: "Nothing distilled to promote", status: :unprocessable_entity)
      end
      backlink = "Video: #{@source.title.presence || @source.source_uri} - " \
                 "#{@source.source_uri} (distilled #{distilled.content_hash.to_s[0, 12]})"
      trace = "media:#{@source.id}"

      lesson = Lesson.where(source_trace_id: trace).first
      if lesson
        lesson.update!(content: content, context: backlink)
      else
        lesson = Lesson.create!(
          content: content,
          context: backlink,
          tags: ["video-distillation"],
          source_type: "distill",
          source_trace_id: trace
        )
      end

      Job.enqueue_idempotent!(
        type: "embed",
        payload: { table: "lessons", id: lesson.id, text: content },
        priority: 10,
        fingerprint: Digest::MD5.hexdigest("embed-lessons-#{lesson.id}-#{distilled.content_hash}")
      )

      PipelineRun.where(media_source_id: @source.id, stage: "promoted").delete_all
      PipelineRun.create!(
        media_source_id: @source.id,
        stage: "promoted",
        status: "done",
        artifact_path: distilled.artifact_path,
        content_hash: distilled.content_hash,
        run_params: { "lesson_id" => lesson.id, "embed" => "enqueued" },
        started_at: Time.current,
        finished_at: Time.current
      )

      redirect_to transcription_path(@source.id, stage: "promoted")
    end

    def cancel
      n = source_jobs(@source.id).where(status: %w[pending running]).update_all(status: "dead")
      @source.update!(ingest_status: "cancelled")
      flash[:notice] = "Cancelled: stopped #{n} queued/running job#{"s" unless n == 1}."
      redirect_to transcription_path(@source.id)
    end

    def retry
      requeue_ingest(@source)
      flash[:notice] = "Re-queued: re-runs from the first incomplete stage; already-complete stages are skipped."
      redirect_to transcription_path(@source.id)
    end

    def update_primer
      tags = params[:tags].to_s.split(",").map(&:strip).reject(&:empty?)
      @source.update!(primer_text: params[:primer_text].to_s.strip, tags: tags)
      if params[:rerun].present?
        PipelineRun.where(media_source_id: @source.id, stage: %w[distilled timeline published]).delete_all
        requeue_ingest(@source)
        flash[:notice] = "Primer saved: distill/timeline re-queued with the new primer."
      else
        flash[:notice] = "Primer saved. It applies on the next (re-)run of transcription and distill."
      end
      redirect_to transcription_path(@source.id)
    end

    def map_speaker
      key = params[:speaker_key].to_s.strip
      name = params[:speaker_name].to_s.strip
      if key.present? && name.present?
        map = (@source.speaker_map || {}).merge(key => name)
        @source.update!(speaker_map: map)
        flash[:notice] = "Mapped #{key} to #{name}."
      end
      redirect_to transcription_path(@source.id, anchor: "seg-0")
    end

    def extract_moment
      payload = {
        "media_source_id" => @source.id,
        "start_sec" => params[:start_sec].to_i,
        "end_sec" => params[:end_sec].to_i,
        "kind" => params[:kind],
        "title" => params[:title]
      }
      Job.enqueue_idempotent!(
        type: "extract_moment",
        payload: payload,
        priority: 5,
        fingerprint: Digest::MD5.hexdigest("extract_moment-#{@source.id}-#{params[:start_sec]}-#{params[:end_sec]}")
      )
      flash[:notice] = "Extraction queued for #{params[:title]}"
      redirect_to transcription_path(@source.id)
    end

    def purge
      title = @source.title.presence || @source.source_uri
      dir = retention_dir(@source)
      source_jobs(@source.id).delete_all
      @source.destroy!
      purge_dir(dir, @source.id)
      flash[:notice] = "Purged: #{title} (rows + transcripts on disk)."
      redirect_to transcriptions_path
    end

    private

    def load_source
      @source = MediaSource.includes(:pipeline_runs).find_by(id: params[:id])
      render(plain: "Transcription not found", status: :not_found) unless @source
    end

    def safe_subsystem_health
      ZtranscribeSubsystemHealthService.check
    rescue StandardError
      nil
    end

    def requeue_ingest(source)
      n = source_jobs(source.id).where(type: "ingest_media").where.not(status: "running")
                                .update_all(status: "pending", attempts: 0, error_message: nil, next_run_at: Time.current)
      if n.zero?
        Job.enqueue_idempotent!(
          type: "ingest_media",
          payload: { "media_source_id" => source.id, "profile" => "standard" },
          priority: 10,
          fingerprint: Digest::MD5.hexdigest("ingest_media-#{source.id}")
        )
      end
      source.update!(ingest_status: "queued")
    end

    def source_jobs(id)
      Job.where(type: %w[ingest_media transcribe_chunk embed])
         .where("payload->>'media_source_id' = ?", id.to_s)
    end

    def retention_dir(source)
      path = source.pipeline_runs.map(&:artifact_path).compact.first
      path && File.dirname(path)
    end

    def purge_dir(dir, id)
      return unless dir && Dir.exist?(dir)
      return unless dir.include?("/ingest-sources/") && File.basename(dir) == id.to_s

      FileUtils.rm_rf(dir)
    rescue StandardError
      nil
    end

    def pipeline_error
      job = Job.where(type: %w[ingest_media transcribe_chunk embed])
               .where("payload->>'media_source_id' = ?", @source.id.to_s)
               .where.not(error_message: nil)
               .where.not(status: "completed")
               .order(updated_at: :desc)
               .first
      return nil unless job

      {
        id: job.id,
        stage: job.type,
        status: job.status.to_s,
        attempts: job.attempts,
        message: job.error_message,
        retrying: %w[pending running].include?(job.status.to_s) && job.attempts.to_i.positive?
      }
    rescue StandardError
      nil
    end

    def load_doubts
      raw = @runs.find { |r| r.stage == "raw" && r.status == "done" }
      return unless raw&.artifact_path

      json = raw.artifact_path.sub(/\.txt\z/, ".json")
      return unless File.file?(json)

      diarized = @runs.find { |r| r.stage == "diarized" && r.status == "done" }
      detector = DoubtDetector.new(json, KnownTerm.known_forms, diarized&.artifact_path, @source.speaker_map || {})
      @doubts = detector.doubts
      @transcript_segments = detector.segments
    rescue StandardError
      @doubts = []
      @transcript_segments = []
    end

    def worker_log_tail(job_id = nil, lines: 80)
      log = File.join(ENV["XDG_STATE_HOME"] || File.expand_path("~/.local/state"), "zsh", "zdots-worker.log")
      return nil unless File.file?(log)

      all = File.readlines(log)
      if job_id
        scoped = all.select { |l| l.include?("[JOB #{job_id.to_s[0, 8]}") }
        return scoped.last(lines).join unless scoped.empty?
      end
      all.last(lines).join
    rescue StandardError
      nil
    end

    def capture_metadata(url)
      env = { "PATH" => "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin" }
      out, status = Open3.capture2e(env, "yt-dlp", "--dump-json", "--skip-download", url)
      unless status.success?
        flash[:alert] = "Could not fetch metadata (yt-dlp): #{out.lines.last(2).join.strip}"
        return nil
      end
      JSON.parse(out)
    rescue JSON::ParserError
      flash[:alert] = "Unexpected metadata from yt-dlp."
      nil
    end

    def upsert_source(info)
      attrs = {
        source_type: (info["extractor_key"] || "url").downcase,
        source_uri: info["webpage_url"],
        source_id: info["id"],
        title: info["title"],
        duration_sec: info["duration"],
        ingest_status: "queued"
      }
      if (src = MediaSource.find_by(source_uri: info["webpage_url"]))
        src.update!(attrs)
        src
      else
        MediaSource.create!(attrs.merge(
          source_snapshot: {
            "captured_by" => "media-pipeline/ztranscribe",
            "channel" => (info["channel"] || info["uploader"]),
            "upload_date" => info["upload_date"],
            "view_count" => info["view_count"],
            "webpage_url" => info["webpage_url"],
            "duration_sec" => info["duration"]
          }
        ))
      end
    end

    def read_artifact(run)
      return nil unless run&.artifact_path && File.file?(run.artifact_path)

      File.read(run.artifact_path)
    rescue StandardError => e
      "(could not read transcript: #{e.message})"
    end
  end
end
