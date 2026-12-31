# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "open3"
require "tmpdir"
require "yaml"

# Extracts timestamped clips from one or more catalog MediaAssets (published or
# vaulted/private) or external source files and chains them into a vertical
# 1080x1920 Short or montage with Strategy C audio conditioning, safe-zone ASS
# captions, and optional title/date/terminal overlays.
class ClipMontageBuilderService
  class SourceGuard < StandardError
    attr_reader :code, :asset_id

    def initialize(asset_id:, code:)
      @asset_id = asset_id
      @code = code
      super("#{code}: source asset ##{asset_id} is not currently public in its playlist")
    end
  end

  Result = Data.define(
    :output_path, :ass_path, :vtt_path, :manifest_path,
    :keyframes, :duration_seconds, :sha256, :loudness, :staged_path
  )

  ClipSpec = Data.define(:source_path, :start_sec, :end_sec, :asset_id, :label, :vtt, :speaker, :archive_source, :framing, :seam)

  OVERLAY_STYLES = {
    "header" => "Header",
    "terminal" => "Terminal",
    "badge" => "Badge"
  }.freeze

  FRAMING_MODES = %w[auto crop pillarbox].freeze
  DEFAULT_CRF = 22
  DEFAULT_FRAMING = "auto"
  DEFAULT_TRANSITION_SECONDS = 0.45
  DEFAULT_AUDIO_PRESET = FieldAudioConditioningService::DEFAULT_PRESET

  def self.build(manifest, output_dir: nil, stage: false, ffmpeg_bin: nil)
    new(ffmpeg_bin: ffmpeg_bin).build(manifest, output_dir: output_dir, stage: stage)
  end

  def self.load_manifest(path)
    raw = File.read(path)
    parsed = path.end_with?(".json") ? JSON.parse(raw) : YAML.safe_load(raw, permitted_classes: [], aliases: false)
    raise ArgumentError, "Manifest must be a YAML or JSON mapping" unless parsed.is_a?(Hash)

    parsed
  end

  def self.parse_timestamp(value)
    return value.to_f if value.is_a?(Numeric)

    str = value.to_s.strip
    raise ArgumentError, "Timestamp cannot be blank" if str.empty?
    return str.to_f if str.match?(/\A\d+(?:\.\d+)?\z/)

    parts = str.split(":").map(&:to_f)
    case parts.length
    when 2
      (parts[0] * 60.0) + parts[1]
    when 3
      (parts[0] * 3600.0) + (parts[1] * 60.0) + parts[2]
    else
      raise ArgumentError, "Unsupported timestamp format: #{str}"
    end
  end

  def self.parse_vtt_cues(vtt)
    cues = []
    vtt.to_s.split(/\r?\n\r?\n/).each do |block|
      lines = block.lines.map(&:strip).reject(&:empty?)
      ts_idx = lines.index { |line| line.include?("-->") }
      next unless ts_idx

      start_raw, end_raw = lines[ts_idx].split("-->").map { |s| s.strip.split(/\s+/).first }
      text = lines[(ts_idx + 1)..].join(" ").gsub(/<[^>]+>/, "").strip
      next if text.empty?

      cues << {
        start_sec: parse_timestamp(start_raw),
        end_sec: parse_timestamp(end_raw),
        text: text
      }
    end
    cues
  end

  def self.search_transcripts(query, target_slug: nil, limit: 15)
    pattern = Regexp.new(query.to_s, Regexp::IGNORECASE)
    scope = MediaAsset.where.not(transcript_vtt: [nil, ""]).where.not(status: %w[canceled duplicate])
    if target_slug.present?
      target = MediaTarget.find_by!(slug: target_slug)
      scope = scope.where(media_target_id: target.id)
    end

    matches = []
    scope.order(id: :desc).find_each do |asset|
      cues = parse_vtt_cues(asset.transcript_vtt).select { |cue| cue[:text].match?(pattern) }
      next if cues.empty?

      matches << {
        asset_id: asset.id,
        target_slug: asset.media_target&.slug,
        status: asset.status,
        privacy: asset.privacy,
        title: asset.title,
        duration_seconds: asset.duration_seconds.to_f.round(1),
        hits: cues.first(5).map do |cue|
          {
            start: format_mmss(cue[:start_sec]),
            end: format_mmss(cue[:end_sec]),
            text: cue[:text]
          }
        end
      }
      break if matches.length >= limit
    end
    matches
  end

  def self.search_archive(query, transcripts_dir: nil, limit: 15)
    dir = transcripts_dir.presence || PipelineConfigService.transcripts_dir
    return [] unless dir.present? && File.directory?(dir)

    pattern = Regexp.new(query.to_s, Regexp::IGNORECASE)
    matches = []

    Dir.glob(File.join(dir, "*.yml")).sort.each do |path|
      data = YAML.safe_load_file(path, permitted_classes: [Date, Time], aliases: false)
      next unless data.is_a?(Hash)

      speaker_map = data["speaker_map"].is_a?(Hash) ? data["speaker_map"] : {}
      turns = Array(data["turns"])
      hits = []
      turns.each_with_index do |turn, idx|
        next unless turn.is_a?(Hash)

        text = turn["text"].to_s
        next unless text.match?(pattern)

        spk_code = turn["speaker"].to_s
        spk_info = speaker_map[spk_code].is_a?(Hash) ? speaker_map[spk_code] : {}
        spk_name = spk_info["name"].presence || spk_code.presence || "Unknown"
        spk_role = spk_info["role"].presence
        hits << {
          turn: idx + 1,
          timestamp: turn["timestamp"].presence || turn["start"].presence,
          speaker: spk_role ? "#{spk_name} (#{spk_role})" : spk_name,
          excerpt: excerpt_around_match(text, pattern)
        }
        break if hits.length >= 4
      end
      next if hits.empty?

      matches << {
        archive_slug: File.basename(path, ".yml"),
        path: path,
        speakers: speaker_map.values.filter_map { |v| v.is_a?(Hash) ? v["name"] : nil }.uniq,
        hits: hits
      }
      break if matches.length >= limit
    end
    matches
  end

  def self.excerpt_around_match(text, pattern, radius: 95)
    clean = text.gsub(/\s+/, " ").strip
    m = clean.match(pattern)
    return clean[0, radius * 2] unless m

    start_i = [m.begin(0) - radius, 0].max
    end_i = [m.end(0) + radius, clean.length].min
    prefix = start_i.positive? ? "..." : ""
    suffix = end_i < clean.length ? "..." : ""
    "#{prefix}#{clean[start_i...end_i]}#{suffix}"
  end

  def self.format_mmss(seconds)
    total = seconds.to_f
    mins = (total / 60).to_i
    secs = total % 60
    format("%02d:%05.2f", mins, secs)
  end

  def initialize(ffmpeg_bin: nil)
    @ffmpeg_bin = ffmpeg_bin || resolve_ffmpeg_binary
  end

  def build(manifest, output_dir: nil, stage: false)
    raise ArgumentError, "FFmpeg binary not found" unless @ffmpeg_bin

    spec = normalize_manifest(manifest)
    slug = sanitize_slug(spec["output_slug"].presence || spec["title"].presence || "clip-montage")
    dest_dir = output_dir.present? ? File.expand_path(output_dir) : Rails.root.join("storage", "clip_montages", slug).to_s
    FileUtils.mkdir_p(dest_dir)
    FileUtils.chmod(0o700, dest_dir)

    clips = resolve_clips(spec.fetch("clips"), default_framing: spec["framing"])
    timeline_cues = build_timeline_captions(clips, spec)
    overlays = build_overlays(clips, spec)

    ass_path = File.join(dest_dir, "#{slug}.ass")
    vtt_path = File.join(dest_dir, "#{slug}.vtt")
    output_path = File.join(dest_dir, "#{slug}.mp4")
    manifest_path = File.join(dest_dir, "manifest_result.json")

    write_ass(ass_path, timeline_cues, overlays)
    write_vtt(vtt_path, timeline_cues)

    Dir.mktmpdir("clip-montage-src-", dest_dir) do |scratch_dir|
      local_inputs = stage_local_sources(clips, scratch_dir)
      render_montage!(clips, local_inputs, ass_path, output_path, spec)
    end

    transition = spec["transition_seconds"].to_f
    duration = (clips.sum { |clip| clip.end_sec - clip.start_sec } + ([clips.length - 1, 0].max * transition)).round(2)
    keyframes = extract_keyframes(output_path, dest_dir, duration)
    loudness = measure_loudness(output_path)
    sha256 = Digest::SHA256.file(output_path).hexdigest
    staged_path = stage ? stage_to_intake!(output_path, spec["target_slug"]) : nil

    guest_review_required = clips.any? { |clip| clip.speaker.present? || clip.archive_source.present? }

    result_payload = {
      schema_version: 1,
      title: spec["title"],
      output_slug: slug,
      target_slug: spec["target_slug"],
      framing: spec["framing"],
      audio_preset: spec["audio_preset"],
      guest_review_required: guest_review_required,
      duration_seconds: duration,
      sha256: sha256,
      loudness: loudness,
      output_path: output_path,
      staged_path: staged_path,
      clips: clips.map do |clip|
        {
          asset_id: clip.asset_id,
          start_sec: clip.start_sec,
          end_sec: clip.end_sec,
          label: clip.label,
          speaker: clip.speaker,
          archive_source: clip.archive_source,
          framing: clip.framing
        }.compact
      end
    }
    File.write(manifest_path, JSON.pretty_generate(result_payload))
    FileUtils.chmod(0o600, manifest_path)

    Result.new(
      output_path: output_path,
      ass_path: ass_path,
      vtt_path: vtt_path,
      manifest_path: manifest_path,
      keyframes: keyframes,
      duration_seconds: duration,
      sha256: sha256,
      loudness: loudness,
      staged_path: staged_path
    )
  end

  private

  def normalize_manifest(manifest)
    raise ArgumentError, "Manifest must be a Hash" unless manifest.is_a?(Hash)

    spec = manifest.transform_keys(&:to_s)
    clips = spec["clips"]
    raise ArgumentError, "Manifest must include a non-empty clips array" unless clips.is_a?(Array) && clips.any?

    spec["audio_preset"] = (spec["audio_preset"].presence || DEFAULT_AUDIO_PRESET).to_s
    spec["framing"] = normalize_framing(spec["framing"])
    spec["crf"] = (spec["crf"] || DEFAULT_CRF).to_i
    spec["auto_captions"] = true unless spec.key?("auto_captions")
    spec["audio_waveforms"] = !!spec["audio_waveforms"]
    spec["waveform_y"] = spec.fetch("waveform_y", 1510).to_i.clamp(700, 1500)
    spec["show_clip_badges"] = true unless spec.key?("show_clip_badges")
    spec["transition_seconds"] = (spec.key?("transition_seconds") ? spec["transition_seconds"].to_f : (clips.length > 1 ? DEFAULT_TRANSITION_SECONDS : 0.0)).clamp(0.0, 2.0)
    spec["photo_overlays"] = Array(spec["photo_overlays"]).map do |raw|
      item = raw.transform_keys(&:to_s)
      path = File.expand_path(item.fetch("path").to_s)
      raise ArgumentError, "Photo overlay is not a readable file: #{path}" unless File.file?(path) && File.readable?(path)
      start_sec = self.class.parse_timestamp(item.fetch("start"))
      end_sec = self.class.parse_timestamp(item.fetch("end"))
      raise ArgumentError, "Photo overlay end must exceed start" unless end_sec > start_sec
      crop = Array(item["crop"]).map(&:to_i)
      raise ArgumentError, "Photo overlay crop must contain x, y, width, height" if item["crop"] && crop.length != 4
      raise ArgumentError, "Photo overlay crop width and height must be positive" if crop.length == 4 && (crop[2] <= 0 || crop[3] <= 0)
      {
        "path" => path, "start_sec" => start_sec, "end_sec" => end_sec,
        "crop" => crop.presence, "motion" => item["motion"].to_s,
        "size" => [[item.fetch("size", 360).to_i, 120].max, 900].min,
        "phase" => item.fetch("phase", 0).to_f,
        "pulse_bpm" => [[item.fetch("pulse_bpm", 108).to_f, 40].max, 240].min,
        "brightness" => item.fetch("brightness", 0.12).to_f.clamp(-0.3, 0.5),
        "contrast" => item.fetch("contrast", 1.12).to_f.clamp(0.5, 2.0),
        "saturation" => item.fetch("saturation", 1.0).to_f.clamp(0.0, 2.5),
        "phase_degrees" => item.fetch("phase_degrees", 0).to_f.clamp(-180, 180)
      }
    end
    raise ArgumentError, "At most 8 photo overlays are supported" if spec["photo_overlays"].length > 8
    spec
  end

  def normalize_framing(raw)
    val = (raw.presence || DEFAULT_FRAMING).to_s.downcase
    FRAMING_MODES.include?(val) ? val : DEFAULT_FRAMING
  end

  def resolve_clips(raw_clips, default_framing: DEFAULT_FRAMING)
    raw_clips.map.with_index(1) do |raw, idx|
      item = raw.transform_keys(&:to_s)
      start_sec = self.class.parse_timestamp(item.fetch("start"))
      end_sec = self.class.parse_timestamp(item.fetch("end"))
      raise ArgumentError, "Clip ##{idx} end (#{end_sec}) must exceed start (#{start_sec})" unless end_sec > start_sec

      clip_framing = item["framing"].present? ? normalize_framing(item["framing"]) : default_framing

      if item["asset_id"].present?
        asset = MediaAsset.find(item["asset_id"])
        raise ArgumentError, "Asset ##{asset.id} has no recorded file_path" if asset.file_path.blank?
        raise SourceGuard.new(asset_id: asset.id, code: "source_not_public") unless asset.video_id.present? && asset.privacy == "public"

        ClipSpec.new(
          source_path: asset.file_path,
          start_sec: start_sec,
          end_sec: end_sec,
          asset_id: asset.id,
          label: item["label"],
          vtt: asset.transcript_vtt,
          speaker: item["speaker"],
          archive_source: item["archive_source"],
          framing: clip_framing,
          seam: item["seam"]
        )
      elsif item["source_path"].present?
        expanded = File.expand_path(item["source_path"])
        raise ArgumentError, "Source path does not exist: #{expanded}" unless File.file?(expanded)

        ClipSpec.new(
          source_path: expanded,
          start_sec: start_sec,
          end_sec: end_sec,
          asset_id: nil,
          label: item["label"],
          vtt: item["vtt_path"].present? ? File.read(File.expand_path(item["vtt_path"])) : nil,
          speaker: item["speaker"],
          archive_source: item["archive_source"],
          framing: clip_framing,
          seam: item["seam"]
        )
      else
        raise ArgumentError, "Clip ##{idx} must specify asset_id or source_path"
      end
    end
  end

  def stage_local_sources(clips, scratch_dir)
    cache = {}
    clips.map do |clip|
      cache[clip.source_path] ||= begin
        ext = File.extname(clip.source_path).presence || ".mp4"
        dest = File.join(scratch_dir, "src_#{cache.size}#{ext}")
        stage_source_file(clip.source_path, dest)
      end
    end
  end

  def stage_source_file(source_path, dest)
    if cloud_backed_path?(source_path) || dataless_file?(source_path)
      helper = Rails.root.join("bin", "media_pipeline_coordinated_copy.swift").to_s
      target_size = (File.size(source_path) rescue nil)
      raise MediaStaging::StagingDeferred, "Source file missing or inaccessible: #{File.basename(source_path)}" unless target_size

      if File.exist?(helper)
        out, err, status = Open3.capture3("/usr/bin/swift", helper, source_path, dest, target_size.to_s)
        unless status.success?
          reason = err.strip.presence || out.strip.presence || "coordinated copy exited with status #{status.exitstatus}"
          raise MediaStaging::StagingDeferred, "Cloud File Provider read deferred for #{File.basename(source_path)}: #{reason}"
        end
      else
        raise MediaStaging::StagingDeferred, "Swift coordinated copy helper missing at #{helper}"
      end
    else
      File.open(source_path, "rb") do |src_io|
        File.open(dest, "wb") do |dst_io|
          while (chunk = src_io.read(1024 * 1024))
            dst_io.write(chunk)
          end
        end
      end
    end
    dest
  rescue Errno::EDEADLK, Errno::ETIMEDOUT => e
    raise MediaStaging::StagingDeferred, "Staging #{File.basename(source_path)} deferred due to filesystem lock or timeout: #{e.message}"
  end

  def cloud_backed_path?(source_path)
    path = File.expand_path(source_path.to_s)
    return true if path.include?("/CloudStorage/")

    local_base = (File.expand_path(PipelineConfigService.local_base) rescue nil)
    if local_base && (path == local_base || path.start_with?("#{local_base}#{File::SEPARATOR}"))
      local_root = (PipelineConfigService.local_root rescue nil)
      return File.symlink?(File.expand_path(local_root)) if local_root
    end

    false
  end

  def dataless_file?(path)
    st = File.stat(path)
    st.blocks.zero? && st.size.positive?
  rescue StandardError
    false
  end

  def build_timeline_captions(clips, spec)
    if spec["captions"].is_a?(Array) && spec["captions"].any?
      return spec["captions"].map do |raw|
        item = raw.transform_keys(&:to_s)
        {
          start_sec: self.class.parse_timestamp(item.fetch("start")),
          end_sec: self.class.parse_timestamp(item.fetch("end")),
          text: item.fetch("text").to_s
        }
      end
    end

    return [] unless spec["auto_captions"]

    offset = 0.0
    timeline = []
    clips.each do |clip|
      duration = clip.end_sec - clip.start_sec
      self.class.parse_vtt_cues(clip.vtt).each do |cue|
        next if cue[:end_sec] <= clip.start_sec || cue[:start_sec] >= clip.end_sec

        clipped_start = [cue[:start_sec] - clip.start_sec, 0.0].max + offset
        clipped_end = [cue[:end_sec] - clip.start_sec, duration].min + offset
        next if clipped_end <= clipped_start

        cleaned = clean_sliced_cue_text(cue[:text])
        next if cleaned.empty?

        timeline << {
          start_sec: clipped_start,
          end_sec: clipped_end,
          text: wrap_caption(cleaned)
        }
      end
      offset += duration + (clip.equal?(clips.last) ? 0.0 : spec["transition_seconds"].to_f)
    end
    timeline
  end

  def build_overlays(clips, spec)
    overlays = []
    transition = spec["transition_seconds"].to_f
    header_text = spec["throughline"].presence || spec["title"].presence
    if header_text.present? && spec.fetch("show_title_banner", true)
      total_dur = clips.sum { |c| c.end_sec - c.start_sec } + ([clips.length - 1, 0].max * transition)
      overlays << {
        style: "Header",
        start_sec: 0.2,
        end_sec: [6.0, total_dur].min,
        text: wrap_header(header_text.to_s.upcase)
      }
    end

    offset = 0.0
    clips.each_with_index do |clip, idx|
      duration = clip.end_sec - clip.start_sec
      part_prefix = spec["show_clip_badges"] && clips.length > 1 ? "#{idx + 1}/#{clips.length}" : nil
      badge_parts = [part_prefix, clip.label.presence]
      badge_parts << clip.seam.presence if clips.length > 1
      badge_parts << clip.speaker.presence
      badge_parts.compact!
      badge_text = badge_parts.join(" | ")
      if badge_text.present?
        overlays << {
          style: "Badge",
          start_sec: offset + 0.2,
          end_sec: offset + [4.5, duration].min,
          text: badge_text
        }
      end
      offset += duration + (idx < clips.length - 1 ? transition : 0.0)
    end

    Array(spec["overlays"]).each do |raw|
      item = raw.transform_keys(&:to_s)
      style = OVERLAY_STYLES.fetch(item["style"].to_s.downcase, "Header")
      raw_text = item.fetch("text").to_s
      formatted_text = case style
      when "Header" then wrap_header(raw_text)
      when "Terminal" then wrap_header(raw_text, max_chars: 32)
      else raw_text
      end
      overlays << {
        style: style,
        start_sec: self.class.parse_timestamp(item.fetch("start")),
        end_sec: self.class.parse_timestamp(item.fetch("end")),
        text: formatted_text
      }
    end
    overlays
  end

  def render_montage!(clips, local_inputs, ass_path, output_path, spec)
    input_args = []
    unique_paths = local_inputs.uniq
    path_to_idx = unique_paths.each_with_index.to_h
    unique_paths.each { |path| input_args.concat(["-i", path]) }
    duration = clips.sum { |clip| clip.end_sec - clip.start_sec } + ([clips.length - 1, 0].max * spec["transition_seconds"])
    photos = spec["photo_overlays"]
    photos.each do |photo|
      raise ArgumentError, "Photo overlay ends beyond montage duration" if photo["end_sec"] > duration
      input_args.concat(["-loop", "1", "-framerate", "30", "-t", duration.to_s, "-i", photo["path"]])
    end

    filter_parts = []
    concat_inputs = []
    waveform_lanes = []
    transition = spec["transition_seconds"].to_f
    timeline_offset = 0.0
    clips.each_with_index do |clip, idx|
      local_path = local_inputs[idx]
      in_idx = path_to_idx.fetch(local_path)
      use_pillarbox = clip_uses_pillarbox?(clip.framing, local_path)
      clip_dur = clip.end_sec - clip.start_sec
      pad_breath = (transition.positive? && idx < clips.length - 1) ? transition : 0.0

      v_fade = if transition.positive? && clips.length > 1
        fade_out_at = [clip_dur - 0.18, 0.0].max.round(3)
        ",fade=t=in:st=0:d=0.18,fade=t=out:st=#{fade_out_at}:d=0.18"
      else
        ""
      end
      v_pad = pad_breath.positive? ? ",tpad=stop_duration=#{pad_breath.round(3)}:color=#0f172a" : ""

      if use_pillarbox
        filter_parts << "[#{in_idx}:v]trim=start=#{clip.start_sec}:end=#{clip.end_sec},setpts=PTS-STARTPTS,fps=30,split=2[vbg#{idx}][vfg#{idx}]"
        filter_parts << "[vbg#{idx}]scale=1080:1920:force_original_aspect_ratio=increase,crop=1080:1920,boxblur=24:4[vbgb#{idx}]"
        filter_parts << "[vfg#{idx}]scale=1080:1920:force_original_aspect_ratio=decrease[vfgs#{idx}]"
        filter_parts << "[vbgb#{idx}][vfgs#{idx}]overlay=(W-w)/2:(H-h)/2,setsar=1#{v_fade}#{v_pad}[v#{idx}]"
      else
        filter_parts << "[#{in_idx}:v]trim=start=#{clip.start_sec}:end=#{clip.end_sec},setpts=PTS-STARTPTS," \
                        "scale=1080:1920:force_original_aspect_ratio=increase,crop=1080:1920,fps=30,setsar=1#{v_fade}#{v_pad}[v#{idx}]"
      end

      a_fade = if transition.positive? && clips.length > 1
        afade_out_at = [clip_dur - 0.12, 0.0].max.round(3)
        ",afade=t=in:st=0:d=0.12,afade=t=out:st=#{afade_out_at}:d=0.12"
      else
        ""
      end
      a_pad = pad_breath.positive? ? ",apad=pad_dur=#{pad_breath.round(3)}" : ""

      audio_chain = "[#{in_idx}:a]atrim=start=#{clip.start_sec}:end=#{clip.end_sec},asetpts=PTS-STARTPTS," \
                    "aformat=sample_rates=48000:channel_layouts=stereo#{a_fade}#{a_pad}"
      if spec["audio_waveforms"]
        filter_parts << "#{audio_chain},asplit=2[a#{idx}][awsrc#{idx}]"
        waveform_lanes << {
          input_label: "awsrc#{idx}", start_sec: timeline_offset,
          end_sec: timeline_offset + clip_dur + pad_breath, lane_index: idx
        }
      else
        filter_parts << "#{audio_chain}[a#{idx}]"
      end
      concat_inputs << "[v#{idx}][a#{idx}]"
      timeline_offset += clip_dur + pad_breath
    end

    filter_parts << "#{concat_inputs.join}concat=n=#{clips.length}:v=1:a=1[vcat][acat]"
    video_label = "vcat"
    waveform_colors = %w[0xffc66b 0x72e1d1 0xff6e8a 0xb697ff]
    waveform_lanes.each do |lane|
      idx = lane[:lane_index]
      color = waveform_colors[idx % waveform_colors.length]
      x = 56 + ((idx % 2) * 480)
      y = spec["waveform_y"] + ((idx / 2) * 170)
      start_sec = lane[:start_sec].round(3)
      end_sec = lane[:end_sec].round(3)
      filter_parts << "[#{lane[:input_label]}]showwaves=s=430x132:mode=cline:rate=30:scale=cbrt:colors=#{color}:split_channels=1," \
                      "format=rgba,colorkey=black:0.04:0.0,setpts=PTS+#{start_sec}/TB[awave#{idx}]"
      out_label = "vwave#{idx}"
      filter_parts << "[#{video_label}][awave#{idx}]overlay=x=#{x}:y=#{y}:eval=frame:repeatlast=0:eof_action=pass:" \
                      "enable='between(t,#{start_sec},#{end_sec})'[#{out_label}]"
      video_label = out_label
    end
    photos.each_with_index do |photo, idx|
      image_idx = unique_paths.length + idx
      out_label = "vphoto#{idx}"
      start_sec = photo["start_sec"].round(3)
      end_sec = photo["end_sec"].round(3)
      if photo["motion"] == "gilliam_cutout" && photo["crop"].present?
        x, y, width, height = photo["crop"]
        size = photo["size"]
        phase = photo["phase"]
        filter_parts << "[#{image_idx}:v]crop=#{width}:#{height}:#{x}:#{y},scale=#{size}:#{size},eq=brightness=0.12:contrast=1.18:saturation=0.85,format=rgba," \
                        "geq=r='r(X,Y)':g='g(X,Y)':b='b(X,Y)':a='if(lte(pow((X-W/2)/(W/2),2)+pow((Y-H/2)/(H/2),2),1),255,0)'," \
                        "rotate=0.28*sin(5*t+#{phase}):c=none:ow=rotw(iw):oh=roth(ih)[ph#{idx}]"
        px = "W/2-w/2+260*sin(3.1*t+#{phase})+70*(random(0)-0.5)"
        py = "H/2-h/2+510*sin(5.3*t+#{phase})+110*(random(1)-0.5)"
        filter_parts << "[#{video_label}][ph#{idx}]overlay=x='#{px}':y='#{py}':eval=frame:enable='between(t,#{start_sec},#{end_sec})'[#{out_label}]"
      elsif photo["motion"] == "kaleidoscope"
        pulse_hz = photo["pulse_bpm"] / 60.0
        brightness = photo["brightness"]
        contrast = photo["contrast"]
        saturation = photo["saturation"]
        phase_degrees = photo["phase_degrees"]
        filter_parts << "[#{image_idx}:v]scale=540:960,split=4[ka#{idx}][kb#{idx}][kc#{idx}][kd#{idx}]"
        filter_parts << "[kb#{idx}]hflip[kbh#{idx}]"
        filter_parts << "[kc#{idx}]vflip[kcv#{idx}]"
        filter_parts << "[kd#{idx}]hflip,vflip[kdhv#{idx}]"
        filter_parts << "[ka#{idx}][kbh#{idx}]hstack=inputs=2[ktop#{idx}]"
        filter_parts << "[kcv#{idx}][kdhv#{idx}]hstack=inputs=2[kbottom#{idx}]"
        filter_parts << "[ktop#{idx}][kbottom#{idx}]vstack=inputs=2[kbase#{idx}]"
        filter_parts << "[kbase#{idx}]split=2[kfull#{idx}][khalf_src#{idx}]"
        filter_parts << "[khalf_src#{idx}]scale=540:960[khalf#{idx}]"
        filter_parts << "[kfull#{idx}][khalf#{idx}]overlay=270:480[kfold1_#{idx}]"
        filter_parts << "[kfold1_#{idx}]split=2[kquarter_base#{idx}][kquarter_src#{idx}]"
        filter_parts << "[kquarter_src#{idx}]scale=270:480[kquarter#{idx}]"
        filter_parts << "[kquarter_base#{idx}][kquarter#{idx}]overlay=405:720[kfold2_#{idx}]"
        filter_parts << "[kfold2_#{idx}]split=2[keighth_base#{idx}][keighth_src#{idx}]"
        filter_parts << "[keighth_src#{idx}]scale=135:240[keighth#{idx}]"
        filter_parts << "[keighth_base#{idx}][keighth#{idx}]overlay=472:840[kfold3_#{idx}]"
        filter_parts << "[kfold3_#{idx}]split=2[ksixteenth_base#{idx}][ksixteenth_src#{idx}]"
        filter_parts << "[ksixteenth_src#{idx}]scale=68:120[ksixteenth#{idx}]"
        filter_parts << "[ksixteenth_base#{idx}][ksixteenth#{idx}]overlay=506:900[kfold4_#{idx}]"
        filter_parts << "[kfold4_#{idx}]split=2[kthirtysecond_base#{idx}][kthirtysecond_src#{idx}]"
        filter_parts << "[kthirtysecond_src#{idx}]scale=34:60[kthirtysecond#{idx}]"
        filter_parts << "[kthirtysecond_base#{idx}][kthirtysecond#{idx}]overlay=523:930[kfold5_#{idx}]"
        filter_parts << "[kfold5_#{idx}]split=2[ksixtyfourth_base#{idx}][ksixtyfourth_src#{idx}]"
        filter_parts << "[ksixtyfourth_src#{idx}]scale=18:32[ksixtyfourth#{idx}]"
        filter_parts << "[ksixtyfourth_base#{idx}][ksixtyfourth#{idx}]overlay=531:944," \
                        "crop=1080:1920,chromashift=crh=3:cbh=-3:crv=2:cbv=-2," \
                        "lenscorrection=k1=-0.12:k2=0.025:cx=0.5:cy=0.5," \
                        "hue=h='#{phase_degrees}+18*sin(2*PI*t*#{pulse_hz.round(4)})':s=#{saturation}," \
                        "eq=brightness='#{brightness}+0.08*sin(2*PI*t*#{pulse_hz.round(4)})':contrast=#{contrast}:eval=frame," \
                        "rotate=0.045*sin(1.4*t):ow=1080:oh=1920:c=black[ph#{idx}]"
        pulse_mix = "(0.14+0.10*(0.5+0.5*sin(2*PI*T*#{pulse_hz.round(4)})))"
        filter_parts << "[#{video_label}][ph#{idx}]blend=all_expr='A*(1-#{pulse_mix})+B*#{pulse_mix}':" \
                        "enable='between(t,#{start_sec},#{end_sec})'[#{out_label}]"
      else
        filter_parts << "[#{image_idx}:v]split=2[phrawbg#{idx}][phrawfg#{idx}]"
        filter_parts << "[phrawbg#{idx}]scale=1080:1920:force_original_aspect_ratio=increase,crop=1080:1920,boxblur=24:4,setsar=1[phbg#{idx}]"
        filter_parts << "[phrawfg#{idx}]scale=1080:1920:force_original_aspect_ratio=decrease,setsar=1[phfg#{idx}]"
        filter_parts << "[phbg#{idx}][phfg#{idx}]overlay=(W-w)/2:(H-h)/2[ph#{idx}]"
        filter_parts << "[#{video_label}][ph#{idx}]overlay=0:0:enable='between(t,#{start_sec},#{end_sec})'[#{out_label}]"
      end
      video_label = out_label
    end
    escaped_ass = ass_path.gsub("\\", "\\\\\\\\").gsub(":", "\\:").gsub("'", "\\\\'")
    filter_parts << "[#{video_label}]ass='#{escaped_ass}'[vout]"

    audio_filter = resolve_audio_filter(spec["audio_preset"])
    if audio_filter
      filter_parts << "[acat]#{audio_filter}[aout]"
    else
      filter_parts << "[acat]anull[aout]"
    end

    cmd = [
      @ffmpeg_bin, "-hide_banner", "-loglevel", "error", "-y",
      *input_args,
      "-filter_complex", filter_parts.join(";"),
      "-map", "[vout]", "-map", "[aout]",
      "-c:v", "libx264", "-preset", "medium", "-crf", spec["crf"].to_s, "-pix_fmt", "yuv420p",
      "-c:a", "aac", "-b:a", "192k",
      "-movflags", "+faststart",
      "-map_metadata", "-1",
      output_path
    ]

    _out, err, status = Open3.capture3(*cmd)
    raise "FFmpeg montage render failed: #{err.lines.first.to_s.strip}" unless status.success?
  end

  def resolve_audio_filter(preset)
    return nil if preset == "none"

    FieldAudioConditioningService::PRESETS.fetch(preset) do
      FieldAudioConditioningService::PRESETS.fetch(DEFAULT_AUDIO_PRESET)
    end
  end

  def extract_keyframes(output_path, dest_dir, duration)
    timestamps = [
      [1.5, duration * 0.1].min,
      duration * 0.5,
      [duration - 1.5, duration * 0.85].max
    ].map { |t| [t, 0.0].max.round(2) }

    names = %w[kf_start.jpg kf_mid.jpg kf_end.jpg]
    names.each_with_index.filter_map do |name, idx|
      path = File.join(dest_dir, name)
      _o, _e, st = Open3.capture3(
        @ffmpeg_bin, "-hide_banner", "-loglevel", "error", "-y",
        "-ss", timestamps[idx].to_s, "-i", output_path, "-frames:v", "1", "-q:v", "3", path
      )
      path if st.success? && File.file?(path)
    end
  end

  def measure_loudness(output_path)
    _out, err, _status = Open3.capture3(
      @ffmpeg_bin, "-hide_banner", "-i", output_path,
      "-af", "loudnorm=I=-14:TP=-1.5:LRA=9:print_format=summary", "-f", "null", "-"
    )
    {
      integrated_lufs: err[/Input Integrated:\s+(-?\d+(?:\.\d+)?)/, 1]&.to_f,
      true_peak_dbtp: err[/Input True Peak:\s+(-?\d+(?:\.\d+)?)/, 1]&.to_f,
      lra_lu: err[/Input LRA:\s+(-?\d+(?:\.\d+)?)/, 1]&.to_f
    }.compact
  end

  def stage_to_intake!(output_path, target_slug)
    raise ArgumentError, "target_slug is required when staging a clip montage" if target_slug.blank?

    target = MediaTarget.find_by!(slug: target_slug)
    staged_dir = File.join(PipelineConfigService.local_base, target.slug, "staged")
    raise ArgumentError, "Staged intake directory does not exist: #{staged_dir}" unless File.directory?(staged_dir)

    dest = File.join(staged_dir, File.basename(output_path))
    FileUtils.cp(output_path, dest)
    dest
  end

  def write_ass(ass_path, captions, overlays)
    content = +<<~ASS
      [Script Info]
      ScriptType: v4.00+
      PlayResX: 1080
      PlayResY: 1920
      WrapStyle: 2
      ScaledBorderAndShadow: yes

      [V4+ Styles]
      Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding
      Style: Caption,Helvetica Neue,56,&H00FFFFFF,&H0000FFFF,&H00000000,&H99000000,1,0,0,0,100,100,0,0,3,4,0,2,80,80,380,1
      Style: Header,Helvetica Neue,52,&H0000E5FF,&H0000FFFF,&H00000000,&HB0000000,1,0,0,0,100,100,2,0,3,6,0,8,60,60,150,1
      Style: Terminal,Menlo,40,&H0066FF99,&H0000FFFF,&H00000000,&HC8000000,1,0,0,0,100,100,0,0,3,8,0,8,70,70,260,1
      Style: Badge,Helvetica Neue,42,&H00FFFFFF,&H0000FFFF,&H00000000,&HB0000000,1,0,0,0,100,100,1,0,3,6,0,7,60,60,250,1

      [Events]
      Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
    ASS

    overlays.each do |ov|
      text = ov[:text].to_s.gsub("\n", "\\N")
      content << "Dialogue: 1,#{ass_time(ov[:start_sec])},#{ass_time(ov[:end_sec])},#{ov[:style]},,0,0,0,,#{text}\n"
    end

    captions.each do |cue|
      text = cue[:text].to_s.gsub("\n", "\\N")
      content << "Dialogue: 0,#{ass_time(cue[:start_sec])},#{ass_time(cue[:end_sec])},Caption,,0,0,0,,#{text}\n"
    end

    File.write(ass_path, content)
  end

  def write_vtt(vtt_path, captions)
    content = +"WEBVTT\n\n"
    captions.each do |cue|
      content << "#{vtt_time(cue[:start_sec])} --> #{vtt_time(cue[:end_sec])}\n"
      content << "#{cue[:text]}\n\n"
    end
    File.write(vtt_path, content)
  end

  def wrap_header(text, max_chars: 26)
    return text.to_s if text.to_s.include?("\n")

    wrap_caption(text, max_chars: max_chars)
  end

  def clean_sliced_cue_text(text)
    text.to_s.sub(/\A'(?:s|re|ve|ll|d|t|m)\b[\s,]*/i, "").strip
  end

  def wrap_caption(text, max_chars: 36)
    words = text.to_s.split(/\s+/)
    lines = []
    current = +""
    words.each do |word|
      if current.empty?
        current << word
      elsif (current.length + 1 + word.length) <= max_chars
        current << " " << word
      else
        lines << current
        current = +word
      end
    end
    lines << current unless current.empty?
    lines.join("\n")
  end

  def ass_time(sec)
    h = (sec / 3600).to_i
    m = ((sec % 3600) / 60).to_i
    s = sec % 60
    format("%d:%02d:%05.2f", h, m, s)
  end

  def vtt_time(sec)
    h = (sec / 3600).to_i
    m = ((sec % 3600) / 60).to_i
    s = sec % 60
    format("%02d:%02d:%06.3f", h, m, s)
  end

  def sanitize_slug(raw)
    slug = raw.to_s.downcase.gsub(/[^a-z0-9]+/, "-").gsub(/\A-|-\z/, "")
    slug.presence || "clip-montage"
  end

  def clip_uses_pillarbox?(framing, local_path)
    return true if framing == "pillarbox"
    return false if framing == "crop"

    landscape_video?(local_path)
  end

  def landscape_video?(path)
    ffprobe = resolve_ffprobe_binary
    return false unless ffprobe

    out, _err, status = Open3.capture3(
      ffprobe, "-v", "error", "-select_streams", "v:0",
      "-show_entries", "stream=width,height:stream_tags=rotate:stream_side_data=rotation",
      "-of", "default=noprint_wrappers=1", path
    )
    return false unless status.success?

    width = out[/^width=(\d+)/, 1].to_i
    height = out[/^height=(\d+)/, 1].to_i
    rotation = (out[/^(?:TAG:rotate|rotation)=(-?\d+)/, 1] || "0").to_i.abs % 180
    return false if width.zero? || height.zero?

    display_w, display_h = rotation == 90 ? [height, width] : [width, height]
    display_w > display_h
  end

  def resolve_ffprobe_binary
    sibling = File.join(File.dirname(@ffmpeg_bin), "ffprobe")
    return sibling if File.file?(sibling) && File.executable?(sibling)

    bin = PipelineConfigService.ffprobe_bin
    executable_binary?(bin) ? bin : nil
  end

  def resolve_ffmpeg_binary
    bin = PipelineConfigService.ffmpeg_bin
    executable_binary?(bin) ? bin : nil
  end

  def executable_binary?(bin)
    return false if bin.blank?

    bin.include?("/") ? (File.file?(bin) && File.executable?(bin)) : system("which", bin, out: File::NULL, err: File::NULL)
  end
end
