# frozen_string_literal: true

require "open3"
require "json"

# Automated AV quality grader that runs during enrichment and stores results in
# sidecar_data["auto_grade"]. Provides traffic-light scores for audio level,
# audio clarity, video completeness, and transcript coverage so the operator
# can make an informed editorial decision without watching the full recording.
#
# All analysis is local and quota-free (ffprobe + ffmpeg loudnorm pass).
# Failure is non-fatal: a partial or empty grade is still stored.
#
# Grade schema (stored as sidecar_data["auto_grade"]):
#   graded_at       ISO-8601 timestamp
#   duration_s      Float -- confirmed recording duration in seconds
#   video:
#     resolution    "1920x1080"
#     codec         "h264"
#     fps           Float
#     score         "good" | "warn" | "fail"
#     notes         [String]
#   audio:
#     track_count   Integer
#     integrated_lufs Float   (EBU R128 integrated loudness)
#     true_peak_dbfs  Float
#     lra             Float   (loudness range)
#     sample_rate     Integer
#     score           "good" | "warn" | "fail"
#     notes           [String]
#   transcript:
#     word_count    Integer
#     cue_count     Integer
#     words_per_minute Float
#     score         "good" | "warn" | "fail"
#     notes         [String]
#   overall:
#     score         "good" | "warn" | "fail"
#     summary       String  -- one-line human rationale suggestion
#     recommend_decision  String  -- "publish" | "hold_for_edit" | nil
class VideoAutoGradeService
  # Acceptable video thresholds
  MIN_FPS              = 23.0
  MIN_HEIGHT_PX        = 480
  PREFERRED_HEIGHT_PX  = 720

  # EBU R128 / YouTube loudness targets (relaxed bounds to prevent false holds on live/field audio)
  TARGET_INTEGRATED_LUFS  = -14.0
  INTEGRATED_WARN_LOW     = -28.0
  INTEGRATED_WARN_HIGH    = -6.0
  TRUE_PEAK_WARN_DBFS     = 1.5
  LRA_WARN_HIGH           = 25.0

  # Transcript coverage thresholds (words per minute -- spoken presentation pace)
  WPM_WARN_LOW  = 30.0   # sparse or thoughtful screencast pace
  WPM_WARN_HIGH = 260.0  # conversational pace limit

  # Whisper repetition-loop guard (ratio of unique non-empty VTT cue lines)
  UNIQUE_CUE_RATIO_WARN   = 0.70
  UNIQUE_CUE_RATIO_FAIL   = 0.40
  MIN_CUES_FOR_LOOP_CHECK = 20

  def self.grade(video_path:, transcript_text: nil, transcript_vtt: nil, duration_seconds: nil, ffmpeg_bin: nil, ffprobe_bin: nil, asset: nil)
    new(
      video_path: video_path,
      transcript_text: transcript_text,
      transcript_vtt: transcript_vtt,
      duration_seconds: duration_seconds,
      ffmpeg_bin: ffmpeg_bin,
      ffprobe_bin: ffprobe_bin,
      asset: asset
    ).grade
  end

  def initialize(video_path:, transcript_text: nil, transcript_vtt: nil, duration_seconds: nil, ffmpeg_bin: nil, ffprobe_bin: nil, asset: nil)
    @video_path       = video_path
    @transcript_text  = transcript_text.to_s
    @transcript_vtt   = transcript_vtt.to_s
    @duration_seconds = duration_seconds
    @ffmpeg_bin       = ffmpeg_bin  || resolve_bin("ffmpeg",  PipelineConfigService.ffmpeg_bin)
    @ffprobe_bin      = ffprobe_bin || resolve_bin("ffprobe", PipelineConfigService.ffprobe_bin)
    @asset            = asset
  end

  def grade
    probe        = run_ffprobe
    audio_stats  = run_loudnorm(probe)
    video_grade  = grade_video(probe)
    audio_grade  = grade_audio(probe, audio_stats)
    xscript_grade = grade_transcript(probe)
    overall      = grade_overall(video_grade, audio_grade, xscript_grade)

    duration = probe.dig("format", "duration").to_f
    duration = @duration_seconds.to_f if duration.zero? && @duration_seconds.to_f.positive?

    OtelMetricsService.record_av_grade(
      status: overall["score"],
      lufs: audio_grade.dig("metrics", "integrated_lufs")
    )

    {
      "graded_at"  => Time.current.iso8601,
      "duration_s" => duration.positive? ? duration.round(1) : nil,
      "video"      => video_grade,
      "audio"      => audio_grade,
      "transcript" => xscript_grade,
      "overall"    => overall
    }
  rescue StandardError => e
    Rails.logger.warn("VideoAutoGradeService: grading failed for #{@video_path}: #{e.message}")
    {
      "graded_at" => Time.current.iso8601,
      "error"     => e.message,
      "overall"   => { "score" => "warn", "summary" => "Auto-grade failed; review manually.", "recommend_decision" => nil }
    }
  end

  private

  # -- ffprobe ----------------------------------------------------------------

  def run_ffprobe
    return {} unless @ffprobe_bin && File.exist?(@video_path.to_s)

    cmd = [
      @ffprobe_bin, "-v", "quiet",
      "-print_format", "json",
      "-show_format", "-show_streams",
      @video_path
    ]
    stdout, _err, status = Open3.capture3(*cmd)
    return {} unless status.success?

    JSON.parse(stdout)
  rescue JSON::ParserError
    {}
  end

  # -- ffmpeg loudnorm (audio pass, reads first audio track only) ------------

  def run_loudnorm(probe)
    return {} unless @ffmpeg_bin && File.exist?(@video_path.to_s)

    audio_streams = Array(probe["streams"]).select { |s| s["codec_type"] == "audio" }
    return {} if audio_streams.empty?

    # Use the first audio track (index 0:a:0)
    cmd = [
      @ffmpeg_bin, "-hide_banner", "-nostats",
      "-i", @video_path,
      "-map", "0:a:0",
      "-af", "loudnorm=I=-14:TP=-1.5:LRA=9:print_format=json",
      "-f", "null", "-"
    ]
    _out, stderr, status = Open3.capture3(*cmd)
    return {} unless status.success? || stderr.include?("input_i")

    # loudnorm JSON is embedded in stderr between { and }
    if (json_match = stderr.match(/\{[^{}]+\}/m))
      JSON.parse(json_match[0])
    else
      {}
    end
  rescue JSON::ParserError, StandardError
    {}
  end

  # -- video grading ----------------------------------------------------------

  def grade_video(probe)
    streams = Array(probe["streams"])
    video_stream = streams.find { |s| s["codec_type"] == "video" }
    notes = []

    unless video_stream
      return { "score" => "fail", "notes" => ["No video stream detected"] }
    end

    codec  = video_stream["codec_name"].to_s
    width  = video_stream["width"].to_i
    height = video_stream["height"].to_i
    fps    = evaluate_fps(video_stream["avg_frame_rate"].to_s)

    resolution = "#{width}x#{height}"

    notes << "Low frame rate (#{fps.round(1)} fps; expected >= #{MIN_FPS})" if fps.positive? && fps < MIN_FPS
    notes << "Low resolution (#{height}p; preferred >= #{PREFERRED_HEIGHT_PX}p)" if height.positive? && height < PREFERRED_HEIGHT_PX

    score = if !notes.empty? && height < MIN_HEIGHT_PX
              "fail"
    elsif notes.any?
              "warn"
    else
              "good"
    end

    { "resolution" => resolution, "codec" => codec, "fps" => fps.positive? ? fps.round(2) : nil,
      "score" => score, "notes" => notes }
  end

  # -- audio grading ----------------------------------------------------------

  def grade_audio(probe, loudnorm_stats)
    streams = Array(probe["streams"])
    audio_streams = streams.select { |s| s["codec_type"] == "audio" }
    notes = []

    if audio_streams.empty?
      return { "track_count" => 0, "score" => "fail", "notes" => ["No audio streams detected"] }
    end

    track_count = audio_streams.size
    first = audio_streams.first
    sample_rate = first["sample_rate"].to_i

    integrated  = Float(loudnorm_stats["input_i"], exception: false)
    true_peak   = Float(loudnorm_stats["input_tp"], exception: false)
    lra         = Float(loudnorm_stats["input_lra"], exception: false)
    silent = loudnorm_stats["input_i"] == "-inf"

    # Assess only when loudnorm actually ran
    if silent
      notes << "No measurable audio loudness"
    elsif integrated&.finite?
      if integrated < INTEGRATED_WARN_LOW
        notes << "Audio very quiet (#{integrated.round(1)} LUFS integrated; target #{TARGET_INTEGRATED_LUFS})"
      elsif integrated > INTEGRATED_WARN_HIGH
        notes << "Audio very loud / clipping risk (#{integrated.round(1)} LUFS integrated)"
      elsif (integrated - TARGET_INTEGRATED_LUFS).abs > 10
        notes << "Audio level off target (#{integrated.round(1)} LUFS; target #{TARGET_INTEGRATED_LUFS})"
      end

      notes << "True peak at risk (#{true_peak.round(1)} dBFS)" if true_peak&.finite? && true_peak > TRUE_PEAK_WARN_DBFS
      notes << "High loudness range -- dynamic mic or multiple speakers (#{lra.round(1)} LU)" if lra&.finite? && lra > LRA_WARN_HIGH
    end

    score = if silent || (integrated && integrated > INTEGRATED_WARN_HIGH)
              "fail"
    elsif notes.any?
              "warn"
    else
              "good"
    end

    result = {
      "track_count"  => track_count,
      "sample_rate"  => sample_rate.positive? ? sample_rate : nil,
      "score"        => score,
      "notes"        => notes
    }
    result["integrated_lufs"] = integrated.round(2) if integrated&.finite?
    result["true_peak_dbfs"] = true_peak.round(2) if true_peak&.finite?
    result["lra"] = lra.round(2) if lra&.finite?
    result
  end

  # -- transcript grading -----------------------------------------------------

  def grade_transcript(probe)
    notes      = []
    word_count = @transcript_text.split.size
    cue_count  = @transcript_vtt.scan(/\d{2}:\d{2}:\d{2}/).size

    duration = probe.dig("format", "duration").to_f
    duration = @duration_seconds.to_f if duration.zero? && @duration_seconds.to_f.positive?

    wpm = if duration.positive? && word_count.positive?
            (word_count / (duration / 60.0)).round(1)
    end

    if word_count < 20
      notes << "Very few transcript words (#{word_count}); may be silent, music-only, or failed transcription"
    elsif wpm && wpm < WPM_WARN_LOW
      notes << "Low words-per-minute (#{wpm}); recording may contain long silent passages"
    elsif wpm && wpm > WPM_WARN_HIGH
      notes << "High words-per-minute (#{wpm}); check for transcription noise or repeated phrases"
    end

    notes << "No VTT cues found; captions may be absent" if cue_count.zero? && word_count.positive?

    cue_lines = @transcript_vtt.scan(/\d{2}:\d{2}:\d{2}\.\d{3}\s*-->\s*\d{2}:\d{2}:\d{2}\.\d{3}\n(.+?)(?=\n\n|\z)/m)
                               .map { |m| m.first.gsub(/\s+/, " ").strip.downcase }
                               .reject(&:empty?)
    unique_cue_ratio = if cue_lines.size >= MIN_CUES_FOR_LOOP_CHECK
                         (cue_lines.uniq.size.to_f / cue_lines.size).round(3)
    end
    repetition_loop = false
    if unique_cue_ratio && unique_cue_ratio < UNIQUE_CUE_RATIO_FAIL
      notes << "Severe Whisper repetition loop detected (unique cue ratio #{unique_cue_ratio} across #{cue_lines.size} cues)"
      repetition_loop = true
    elsif unique_cue_ratio && unique_cue_ratio < UNIQUE_CUE_RATIO_WARN
      notes << "Possible Whisper repetition loop (unique cue ratio #{unique_cue_ratio} across #{cue_lines.size} cues)"
    end

    score = if word_count < 10 || repetition_loop
              "fail"
    elsif notes.any?
              "warn"
    else
              "good"
    end

    result = { "word_count" => word_count, "cue_count" => cue_count, "score" => score, "notes" => notes }
    result["words_per_minute"] = wpm if wpm
    result["unique_cue_ratio"] = unique_cue_ratio if unique_cue_ratio
    result
  end

  # -- overall grade ----------------------------------------------------------

  def grade_overall(video, audio, xscript)
    scores = [video["score"], audio["score"], xscript["score"]]

    overall_score = if scores.include?("fail")
                      "fail"
    elsif scores.include?("warn")
                      "warn"
    else
                      "good"
    end

    all_notes = [
      *Array(video["notes"]).map { |n| "Video: #{n}" },
      *Array(audio["notes"]).map { |n| "Audio: #{n}" },
      *Array(xscript["notes"]).map { |n| "Transcript: #{n}" }
    ]

    summary = if overall_score == "good"
                "AV quality looks good. Recording appears complete and publishable."
    elsif overall_score == "warn"
                "Minor issues detected: #{all_notes.first}. Review before publishing."
    else
                "Significant issues: #{all_notes.first(2).join('; ')}. Hold for edit recommended."
    end

    recommend = case overall_score
    when "good" then "publish"
    when "warn" then nil
    when "fail" then "hold_for_edit"
    end

    hold_reasons = evaluate_editorial_hold(video, audio, xscript)

    result = { "score" => overall_score, "summary" => summary, "recommend_decision" => recommend }
    result["editorial_hold_reasons"] = hold_reasons if hold_reasons.any?
    result
  end

  def evaluate_editorial_hold(video, audio, xscript)
    reasons = []

    if @asset
      if @asset.editorial_review_required? && !@asset.editorial_publication_cleared?
        series_label = @asset.media_target&.series_name.presence || @asset.media_target&.slug.presence || "this series"
        reasons << "Target Policy: Raw recordings for '#{series_label}' require operator verification of consent, rights, and sensitive content prior to public release."
      end
      title_rev = @asset.sidecar_data.to_h.dig("title_review")
      if title_rev.is_a?(Hash) && title_rev["status"] == "review_required"
        reasons << "Title Review Gate: #{title_rev['reason'].presence || 'Title flagged for operator review'}."
      end
    end

    { "Audio" => audio, "Video" => video, "Transcript" => xscript }.each do |label, grade|
      next unless grade["score"] == "fail"

      Array(grade["notes"]).each { |note| reasons << "#{label} Quality Flag: #{note}." }
    end

    reasons
  end

  # -- helpers ----------------------------------------------------------------

  def evaluate_fps(avg_frame_rate)
    return 0.0 if avg_frame_rate.blank? || avg_frame_rate == "0/0"

    parts = avg_frame_rate.split("/")
    return 0.0 if parts.size != 2

    num   = parts[0].to_f
    denom = parts[1].to_f
    denom.zero? ? 0.0 : (num / denom)
  end

  def resolve_bin(name, configured)
    return configured if configured.present? && File.executable?(configured.to_s)

    # Use Open3 with an array argv so no shell interpolation occurs (Brakeman-safe).
    stdout, _err, status = Open3.capture3("which", name.to_s)
    candidate = status.success? ? stdout.strip : ""
    candidate.present? ? candidate : nil
  rescue Errno::ENOENT
    nil
  end
end
