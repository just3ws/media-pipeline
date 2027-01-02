# frozen_string_literal: true

require "open3"
require "fileutils"
require "yaml"

# Local, quota-free enrichment steps shared by EnrichMediaAssetJob and
# RetroactiveEnrichmentService: sidecar loading, audio extraction, Metal
# Whisper transcription, transcript cleanup, and metadata resolution.
module MediaEnrichmentSteps
  extend ActiveSupport::Concern

  private

  def load_sidecar(video_path)
    stem = video_path.sub(/\.[^.]+\z/, "")
    yaml_candidates = ["#{stem}.yml", "#{stem}.yaml"]
    sidecar_path = yaml_candidates.find { |p| File.exist?(p) }

    return {} unless sidecar_path

    YAML.safe_load(File.read(sidecar_path), permitted_classes: [Symbol], symbolize_names: true) rescue {}
  end

  def extract_audio(video_path)
    scratch_dir = Rails.root.join("tmp/scratch/#{File.basename(video_path, '.*')}")
    FileUtils.mkdir_p(scratch_dir)
    wav_path = File.join(scratch_dir, "audio_16k.wav")

    return wav_path if File.exist?(wav_path) && File.size(wav_path).positive?

    cmd = ["nice", "-n", "15", "ffmpeg", "-i", video_path, "-vn", "-ar", "16000", "-ac", "1", "-c:a", "pcm_s16le", wav_path, "-y", "-loglevel", "error"]
    otel_env = PanoramicTrailService.subprocess_otel_env
    _out, err, status = otel_env.any? ? Open3.capture3(otel_env, *cmd) : Open3.capture3(*cmd)
    raise "ffmpeg audio extraction failed: #{err}" unless status.success? && File.exist?(wav_path)

    PanoramicTrailService.record_effector!(boundary_uri: "subprocess://ffmpeg/audio_16k_pcm")
    wav_path
  end

  def transcribe_audio(wav_path, target)
    ztranscribe_bin = find_ztranscribe_binary
    raise "ztranscribe executable is unavailable" unless ztranscribe_bin && File.exist?(ztranscribe_bin)

    out_dir = File.dirname(wav_path)
    stem = File.basename(wav_path, ".*")
    prompt = [
      "UGtastic, Software Craftsmanship, Chicago Alt.NET, NUnit, NHibernate, StructureMap, Ruby, Rails, RSpec, Obtiva",
      target.transcription_prompt
    ].compact.map(&:strip).reject(&:blank?).join(", ")

    profile = PipelineConfigService.transcription_profile
    cmd = ["nice", "-n", "15", ztranscribe_bin, wav_path, "--out-dir", out_dir, "--profile", profile, "--json-full", "--prompt", prompt]
    otel_env = PanoramicTrailService.subprocess_otel_env
    t0 = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    _out, err, status = otel_env.any? ? Open3.capture3(otel_env, *cmd) : Open3.capture3(*cmd)
    elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - t0
    raise "ztranscribe failed: #{err}" unless status.success?

    OtelMetricsService.record_transcription_rtf(
      elapsed_seconds: elapsed,
      audio_duration_seconds: try(:asset)&.duration_seconds
    )

    # ztranscribe outputs to out_dir/stem/stem.txt or out_dir/stem.txt
    expected_dir = File.join(out_dir, stem)
    txt_file = File.join(expected_dir, "#{stem}.txt")
    vtt_file = File.join(expected_dir, "#{stem}.vtt")
    json_file = File.join(expected_dir, "#{stem}.json")

    # Fallback to direct out_dir if ztranscribe puts output directly in out_dir
    txt_file = File.join(out_dir, "#{stem}.txt") unless File.exist?(txt_file)
    vtt_file = File.join(out_dir, "#{stem}.vtt") unless File.exist?(vtt_file)
    json_file = File.join(out_dir, "#{stem}.json") unless File.exist?(json_file)

    raise "ztranscribe did not produce transcript text and WebVTT" unless File.file?(txt_file) && File.file?(vtt_file)

    text = File.read(txt_file).strip
    vtt = File.read(vtt_file).strip
    confidence_json = nil
    confidence_json = File.read(json_file) if File.file?(json_file)
    raise "ztranscribe produced empty transcript text or WebVTT" if text.blank? || vtt.blank?

    FileUtils.rm_rf(expected_dir) if Dir.exist?(expected_dir) && expected_dir != out_dir

    PanoramicTrailService.record_effector!(boundary_uri: "subprocess://ztranscribe/fast_complete")
    { text: clean_transcript_text(text), vtt: clean_transcript_text(vtt), profile: profile,
      confidence_json: confidence_json }
  end

  def clean_transcript_text(str)
    return "" if str.blank?

    cleaned = str.encode("UTF-8", invalid: :replace, undef: :replace, replace: "")
    cleaned = cleaned.gsub(/(\b[A-Za-z\s]{5,30}\b)(?:\s+\1){3,}/i, '\1')
    cleaned.strip
  end

  def find_ztranscribe_binary
    PipelineConfigService.transcription_binaries.find { |p| File.exist?(p) && File.executable?(p) }
  end

  def resolve_metadata(asset, target, sidecar, transcript, visual_analysis: nil)
    sidecar = sidecar.with_indifferent_access rescue (sidecar || {})
    transcript ||= {}
    recorded_at = asset.recorded_at || VideoMetadataExtractor.new(asset.file_path).send(:parse_time, nil) || asset.created_at || Time.current
    date_human = recorded_at.strftime("%B %-d, %Y")

    # 1. Title Resolution: retain human-authored titles, otherwise curate from
    # transcript evidence. Sparse speech is held for human review, never guessed.
    title_review_pending = VideoTitleCurationService.awaiting_human_review?(asset) ||
                           sidecar[:title_review].to_h["status"] == "review_required"
    db_title_is_manual = !title_review_pending && asset.title.present? && !asset.title.start_with?("VID_") &&
                         (!VideoTitleGenerator.generated_title?(asset.title, series_name: target.series_name) ||
                          VideoTitleCurationService.human_approved_title?(asset))
    sidecar_title_is_manual = !title_review_pending && sidecar[:title].present? &&
                              (sidecar[:title_review].to_h["status"] != "generated" ||
                               !VideoTitleGenerator.generated_title?(sidecar[:title], series_name: target.series_name))
    if db_title_is_manual
      title = asset.title.to_s.strip.slice(0, 100)
      title_review = { status: "approved", source: "database" }
    elsif sidecar_title_is_manual
      title = sidecar[:title].to_s.strip.slice(0, 100)
      title_review = { status: "approved", source: "sidecar" }
    elsif (visual_title = visual_title_candidate(visual_analysis, target, recorded_at))
      title = visual_title
      title_review = {
        status: "review_required",
        reason: "Sparse transcript; review the screencap-grounded title candidate before release.",
        source: "codex_visual_screencaps",
        candidate: visual_title
      }
    elsif title_review_pending
      title_review = asset.sidecar_data.to_h.dig("title_review").to_h.presence || sidecar[:title_review].to_h.stringify_keys
      title = title_review["candidate"].presence || asset.title.presence ||
              VideoTitleGenerator.review_title(series_name: target.series_name, recorded_at: recorded_at)
    else
      title_result = VideoTitleCurationService.curate(
        transcript: transcript[:text],
        series_name: target.series_name,
        recorded_at: recorded_at,
        context: [
          asset.description,
          sidecar[:description],
          sidecar[:notes],
          sidecar[:prompt],
          target.publication_context
        ].compact_blank.join("\n\n"),
        asset_id: asset.id
      )
      title = title_result.title || VideoTitleGenerator.review_title(series_name: target.series_name, recorded_at: recorded_at)
      title_review = { status: title_result.status, reason: title_result.reason, source: title_result.source }.compact
    end

    # 2. Description Resolution
    # DB pre-flight override > Sidecar override > Template + Spoken Overview
    desc_parts = []
    if asset.description.present? && !asset.description.start_with?("Staged for intake")
      desc_parts << asset.description
    elsif sidecar[:description].present?
      desc_parts << sidecar[:description]
    else
      desc_parts << target.description_template.strip if target.description_template.present?
      notes = sidecar[:notes] || sidecar[:prompt]
      desc_parts << "\nField Notes & Origin Context:\n#{notes.strip}" if notes.present?

      snippet = transcript[:text].to_s.strip.split("\n").first(4).join(" ")
      desc_parts << "\nSpoken Overview:\n\"#{snippet[0..300]}...\"" if snippet.present?
      desc_parts << "\nRecorded: #{date_human}"
    end

    visual_description = visual_analysis.to_h["description_candidate"].to_s.strip
    if visual_analysis.to_h["status"] == "complete" && visual_description.present? &&
        !desc_parts.join("\n\n").include?(visual_description)
      desc_parts << "\nVisual overview:\n#{visual_description}"
    end

    clean_desc = desc_parts.join("\n\n").gsub(/[<>]/, "").strip.slice(0, 5000)
    tags = if asset.tags.present? && Array(asset.tags).any?
             Array(asset.tags).map(&:to_s).take(20)
    else
             (Array(sidecar[:tags]) + Array(target.tags)).uniq.map(&:to_s).take(20)
    end

    # 3. Evergreen & Privacy Resolution
    # DB pre-flight override > Sidecar override > Ephemerality > Target default
    legacy_evergreen = sidecar[:evergreen] == true || sidecar[:pinned] == true
    is_evergreen = asset.evergreen? || (asset.video_id.present? && legacy_evergreen)
    evergreen_candidate = asset.evergreen_candidate? || (asset.video_id.blank? && legacy_evergreen)

    privacy = if asset.privacy.present?
                asset.privacy
    elsif sidecar[:privacy].present?
                sidecar[:privacy]
    elsif is_evergreen || evergreen_candidate || target.ephemerality_enabled?
                "public"
    else
                target.default_privacy || "unlisted"
    end

    { title: title, title_review: title_review, description: clean_desc, tags: tags,
      privacy: privacy, evergreen: is_evergreen, evergreen_candidate: evergreen_candidate }
  end

  def visual_title_candidate(visual_analysis, target, recorded_at)
    analysis = visual_analysis.to_h
    return unless analysis["status"] == "complete"

    topic = analysis["topic_candidate"].to_s.strip.gsub(/\s+/, " ")
    words = topic.split
    return unless words.length.between?(VideoTitleCurationService::MIN_TOPIC_WORDS, VideoTitleCurationService::MAX_TOPIC_WORDS)
    return if topic.match?(/[\u2014<>|\n\r]/)

    VideoTitleGenerator.generate(series_name: target.series_name, recorded_at: recorded_at, topic: topic)
  rescue ArgumentError
    nil
  end
end
