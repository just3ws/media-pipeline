# frozen_string_literal: true

require "cgi"
require "digest"
require "fileutils"
require "json"
require "json_schemer"
require "open3"
require "securerandom"
require "tempfile"
require "time"
require "uri"
require_relative "episode_package_contract"
require_relative "episode_package_draft_store"
require_relative "episode_source_catalog_store"
require_relative "episode_artifact_screen_service"
require_relative "episode_config"
require_relative "episode_public_domain_vault"
require_relative "pipeline_config_service"

class EpisodeRenderBundleService
  OUTPUT_ROOT = EpisodeConfig.storage_path(:render_bundles)
  INPUT_ROOT = EpisodeConfig.storage_path(:render_inputs)
  FFMPEG = PipelineConfigService.ffmpeg_bin
  FFPROBE = PipelineConfigService.ffprobe_bin
  RSVG_CONVERT = "/opt/homebrew/bin/rsvg-convert"
  PLAN_SCHEMA_PATH = EpisodeConfig.schema_path("episode-render-plan.v1.schema.json")
  MAX_PLAN_BYTES = 100_000
  MAX_MEDIA_BYTES = 5_000_000_000
  MAX_CAPTION_BYTES = 2_000_000
  MAX_DURATION_SECONDS = 600
  VIDEO_EXTENSIONS = %w[.mp4 .mov .m4v .webm].freeze
  IMAGE_EXTENSIONS = %w[.jpg .jpeg .png .webp].freeze
  AUDIO_EXTENSIONS = %w[.wav .m4a .mp3 .aac .flac .mp4 .mov .m4v .webm].freeze
  VTT_TIME = /\A(?:(\d{2,}):)?([0-5]\d):([0-5]\d)\.(\d{3})\z/

  Result = Data.define(:status, :bundle_id, :bundle_sha256, :error_codes) do
    def rendered? = status == "rendered_pending_media_review"
  end

  def initialize(
    package_store: EpisodePackageDraftStore.new,
    catalog_store: EpisodeSourceCatalogStore,
    input_root: INPUT_ROOT,
    output_root: OUTPUT_ROOT,
    ffmpeg: FFMPEG,
    ffprobe: FFPROBE,
    rsvg_convert: RSVG_CONVERT,
    pd_vault: EpisodePublicDomainVault.new,
    command_runner: ->(*command) { Open3.capture3(*command, binmode: true) },
    artifact_screen: EpisodeArtifactScreenService.method(:screen),
    clock: -> { Time.now.utc }
  )
    @package_store = package_store
    @catalog_store = catalog_store
    @input_root = File.expand_path(input_root)
    @output_root = File.expand_path(output_root)
    @ffmpeg = ffmpeg
    @ffprobe = ffprobe
    @rsvg_convert = rsvg_convert
    @pd_vault = pd_vault
    @command_runner = command_runner
    @artifact_screen = artifact_screen
    @clock = clock
  end

  # render_plan is a local-only edit manifest. It is never fetched from a source URL.
  # Its beats must match the approved package storyboard in order and identity.
  def render(package_id:, expected_package_sha256:, render_plan:, scanner_path: PipelineConfigService.public_surface_scanner_path)
    completed = false
    record = @package_store.read(package_id)
    return held("package_unavailable") unless record
    return held("package_not_approved_for_render") unless record["status"] == "approved_for_render"
    return held("stale_package_hash") unless record["package_sha256"] == expected_package_sha256
    return held("invalid_render_plan") unless valid_plan_shape?(render_plan, package_id, expected_package_sha256)

    package = record.fetch("package")
    catalog = @catalog_store.read
    validation = EpisodePackageContract.validate(
      package, release_ready: true, source_catalog: catalog,
      automated_release: automated_package_review?(record)
    )
    return held(*validation.error_codes) unless validation.valid?
    return held("render_plan_beat_mismatch") unless matching_beats?(package, render_plan)
    return held("render_input_invalid") unless validate_inputs(package, render_plan)
    return held("render_duration_out_of_range") unless valid_plan_duration?(package, render_plan)

    work_dir = create_private_work_dir
    staged_plan = stage_inputs(render_plan, work_dir)
    return held("render_input_changed") unless staged_plan
    rendered = render_segments(package, staged_plan, work_dir, scanner_path, original_plan: render_plan)
    return held(*rendered.fetch(:errors)) unless rendered.fetch(:ok)

    bundle_id = "render-#{SecureRandom.hex(12)}"
    bundle_dir = File.join(work_dir, bundle_id)
    FileUtils.mkdir_p(bundle_dir, mode: 0o700)
    File.chmod(0o700, bundle_dir)
    files = finalize_outputs(package, render_plan, rendered.fetch(:segments), work_dir, bundle_dir, scanner_path)
    return held(*files.fetch(:errors)) unless files.fetch(:ok)

    current_record = @package_store.read(package_id)
    return held("package_review_changed_during_render") unless current_record &&
      current_record["status"] == "approved_for_render" && current_record["package_sha256"] == expected_package_sha256
    current_catalog = @catalog_store.read
    current_validation = EpisodePackageContract.validate(
      package, release_ready: true, source_catalog: current_catalog,
      automated_release: automated_package_review?(current_record)
    )
    return held("catalog_snapshot_changed_during_render") unless current_validation.valid?

    manifest = build_manifest(
      package, render_plan, files.fetch(:paths), files.fetch(:duration_seconds),
      public_domain_assets: rendered.fetch(:public_domain_assets, []),
      voice_attributions: rendered.fetch(:voice_attributions, [])
    )
    manifest_path = File.join(bundle_dir, "manifest.json")
    write_private(manifest_path, JSON.pretty_generate(manifest) + "\n")
    bundle_sha256 = Digest::SHA256.hexdigest(
      [*manifest.fetch("outputs").sort.map { |name, digest| "#{name}:#{digest}" },
        "manifest:#{Digest::SHA256.file(manifest_path).hexdigest}"].join("\n")
    )
    write_private(File.join(bundle_dir, "bundle.sha256"), "#{bundle_sha256}  manifest.json\n")
    final_bundle_dir = File.join(@output_root, bundle_id)
    File.rename(bundle_dir, final_bundle_dir)
    FileUtils.rm_rf(work_dir)
    completed = true
    result("rendered_pending_media_review", bundle_id, bundle_sha256)
  rescue StandardError
    held("render_failed")
  ensure
    unless completed
      FileUtils.rm_rf(work_dir) if work_dir && File.directory?(work_dir)
      FileUtils.rm_rf(bundle_dir) if bundle_dir && File.directory?(bundle_dir)
      FileUtils.rm_rf(final_bundle_dir) if final_bundle_dir && File.directory?(final_bundle_dir)
    end
  end

  private

  def automated_package_review?(record)
    record.dig("review", "reviewer_kind") == "automated" &&
      record.dig("review", "policy_id") == "ramblin-aimblin-package-release-v1" &&
      record.dig("package", "series", "slug") == "ramblin-aimblin"
  end

  def valid_plan_shape?(plan, package_id, package_sha256)
    return false unless plan.is_a?(Hash)
    return false unless JSON.generate(plan).bytesize <= MAX_PLAN_BYTES
    return false unless plan_schema.validate(plan).none?
    return false unless plan.keys.sort == %w[schema_version package_id package_sha256 format beats].sort
    return false unless plan.fetch("schema_version") == "1.0"
    return false unless plan["package_id"] == package_id && plan["package_sha256"] == package_sha256
    return false unless %w[anchor short].include?(plan["format"])
    return false unless plan["beats"].is_a?(Array) && plan["beats"].any? && plan["beats"].length <= 100

    plan["beats"].all? do |beat|
      beat.is_a?(Hash) && beat.keys.sort == %w[beat_id source_id visual_path visual_sha256 audio_path audio_sha256 captions captions_sha256 captions_media_sha256 duration_seconds].sort &&
        beat["beat_id"].is_a?(String) && beat["source_id"].is_a?(String) &&
        valid_optional_media_fields?(beat) && valid_duration?(beat["duration_seconds"])
    end
  rescue JSON::GeneratorError
    false
  end

  def plan_schema
    @plan_schema ||= JSONSchemer.schema(JSON.parse(File.read(PLAN_SCHEMA_PATH)))
  end

  def valid_optional_media_fields?(beat)
    %w[visual_path audio_path captions].each do |key|
      return false unless beat[key].nil? || beat[key].is_a?(String)
    end
    %w[visual_sha256 audio_sha256 captions_sha256 captions_media_sha256].each do |key|
      return false unless beat[key].nil? || beat[key].match?(/\A[a-f0-9]{64}\z/)
    end
    true
  end

  def valid_duration?(value)
    value.nil? || (value.is_a?(Numeric) && value.finite? && value.positive? && value <= MAX_DURATION_SECONDS)
  end

  def valid_plan_duration?(package, plan)
    durations = package.fetch("storyboard").zip(plan.fetch("beats")).map do |beat, binding|
      beat_duration(beat, binding)
    end
    return false if durations.any? { |duration| !duration || !duration.positive? }

    total = durations.sum
    min = plan.fetch("format") == "short" ? 15 : 30
    max = plan.fetch("format") == "short" ? 180 : MAX_DURATION_SECONDS
    total.between?(min, max)
  end

  def matching_beats?(package, plan)
    expected = package.fetch("storyboard").map { |beat| [beat.fetch("beat_id"), beat.fetch("asset_source_id")] }
    actual = plan.fetch("beats").map { |beat| [beat.fetch("beat_id"), beat.fetch("source_id")] }
    expected == actual
  end

  def validate_inputs(package, plan)
    sources = package.fetch("sources").index_by { |source| source.fetch("source_id") }
    storyboard = package.fetch("storyboard").index_by { |beat| beat.fetch("beat_id") }
    plan.fetch("beats").all? do |binding|
      source = sources[binding.fetch("source_id")]
      beat = storyboard[binding.fetch("beat_id")]
      next false unless source && beat && beat.fetch("asset_source_id") == source.fetch("source_id")
      next false unless source.fetch("rights").in?(%w[cleared not_applicable]) && beat.fetch("rights").in?(%w[cleared not_applicable])
      next false unless source.fetch("consent").in?(%w[confirmed not_applicable]) && beat.fetch("consent").in?(%w[confirmed not_applicable])
      next false if beat.fetch("visual_treatment") == "source_footage" && (!binding["visual_path"] || !binding["visual_sha256"])
      next false if beat.fetch("visual_treatment") == "source_image" && (!binding["visual_path"] || !binding["visual_sha256"])
      next false if beat.fetch("visual_treatment") == "recording" && (!binding["visual_path"] || !binding["visual_sha256"])
      next false if beat.fetch("visual_treatment").in?(%w[source_footage recording]) && !source.fetch("kind").in?(%w[interview public_video])
      if beat.fetch("voice_treatment") == "source_recording"
        if beat.fetch("visual_treatment").in?(%w[source_footage recording])
          next false unless binding["visual_path"] && binding["visual_sha256"] && binding["audio_path"].nil?
        else
          next false unless binding["audio_path"] && binding["audio_sha256"] && binding["visual_path"].nil?
        end
      elsif beat.fetch("voice_treatment") != "no_voice"
        next false unless binding["audio_path"] && binding["audio_sha256"]
      end
      next false if beat.fetch("voice_treatment") == "no_voice" && !binding["duration_seconds"] && beat.fetch("visual_treatment") != "source_footage"
      next false if beat.fetch("voice_treatment") != "no_voice" && (!binding["captions"] || !binding["captions_sha256"] || !binding["captions_media_sha256"])
      next false if beat.fetch("voice_treatment") == "synthetic_narration" && !synthetic_disclosed?(package)
      next false unless duration_bindings_match?(beat, binding)
      next false unless allowed_extensions?(beat, binding)

      path_hash_pairs(binding).all? { |path, sha| valid_media_file?(path, sha) } &&
        valid_caption_file?(binding, beat)
    end
  end

  def synthetic_disclosed?(package)
    package.dig("release", "ai_disclosure").to_s.match?(/synthetic (?:narrat(?:or|ion)|model of Mike Hall's voice)|AI[- ](?:generated|assembled) narration/i)
  end

  def allowed_extensions?(beat, binding)
    if beat.fetch("visual_treatment").in?(%w[source_footage recording])
      return false unless VIDEO_EXTENSIONS.include?(File.extname(binding.fetch("visual_path")).downcase)
    elsif beat.fetch("visual_treatment") == "source_image"
      return false unless IMAGE_EXTENSIONS.include?(File.extname(binding.fetch("visual_path")).downcase)
    end
    if binding["audio_path"]
      return false unless AUDIO_EXTENSIONS.include?(File.extname(binding.fetch("audio_path")).downcase)
    end
    if binding["captions"]
      return false unless File.extname(binding.fetch("captions")).downcase == ".vtt"
    end
    true
  end

  def duration_bindings_match?(beat, binding)
    duration = beat_duration(beat, binding)
    return false unless duration&.positive?

    if binding["audio_path"]
      audio_duration = probe_duration(binding.fetch("audio_path"))
      return false unless audio_duration && audio_duration + 0.1 >= duration
      return false if audio_duration - duration > 1.0
    end
    if binding["visual_path"] && beat.fetch("visual_treatment").in?(%w[source_footage recording])
      visual_duration = probe_duration(binding.fetch("visual_path"))
      return false unless visual_duration && beat.fetch("end_time_seconds") <= visual_duration + 0.1
    end
    true
  end

  def path_hash_pairs(binding)
    %w[visual audio captions].filter_map do |prefix|
      path = binding["#{prefix}_path"] || binding["#{prefix}"]
      sha = binding["#{prefix}_sha256"]
      [path, sha] if path
    end
  end

  def valid_media_file?(path, sha)
    return false unless path.is_a?(String) && sha.is_a?(String) && sha.match?(/\A[a-f0-9]{64}\z/)
    return false if path.include?("\0") || !File.exist?(path) || File.symlink?(path)
    return false if File.symlink?(@input_root)

    expanded = File.expand_path(path)
    lexical_root = File.expand_path(@input_root)
    return false unless expanded.start_with?(lexical_root + File::SEPARATOR)
    cursor = lexical_root
    expanded.delete_prefix(lexical_root + File::SEPARATOR).split(File::SEPARATOR).each do |component|
      cursor = File.join(cursor, component)
      return false if File.symlink?(cursor)
    end
    real = File.realpath(path)
    real_root = File.realpath(@input_root)
    return false unless real.start_with?(real_root + File::SEPARATOR)
    return false unless (File.stat(real_root).mode & 0o077).zero?
    return false unless File.file?(real) && (File.stat(real).mode & 0o077).zero?
    return false unless File.size(real).between?(1, MAX_MEDIA_BYTES)

    Digest::SHA256.file(real).hexdigest == sha
  rescue SystemCallError
    false
  end

  def valid_caption_file?(binding, beat)
    return true if beat.fetch("voice_treatment") == "no_voice"
    caption_media_sha = beat.fetch("voice_treatment") == "source_recording" && binding["audio_path"].nil? ? binding["visual_sha256"] : binding["audio_sha256"]
    return false unless binding.fetch("captions_media_sha256") == caption_media_sha

    captions_path = binding.fetch("captions")
    return false unless File.size(captions_path).between?(1, MAX_CAPTION_BYTES)
    vtt = File.binread(captions_path)

    duration = beat_duration(beat, binding)
    duration && !parse_vtt(vtt, duration).nil?
  rescue SystemCallError
    false
  end

  def create_private_work_dir
    FileUtils.mkdir_p(@output_root, mode: 0o700)
    raise "output_root_symlink" if File.symlink?(@output_root)
    File.chmod(0o700, @output_root)

    Dir.mktmpdir("episode-render-", @output_root).tap { |path| File.chmod(0o700, path) }
  end

  def render_segments(package, plan, work_dir, scanner_path, original_plan: plan)
    segments = []
    used_pd_assets = []
    offset = 0.0
    format_name = plan.fetch("format")
    seed = package.dig("query", "seed").to_s
    pd_audio = format_name == "short" ? @pd_vault&.select_for_beat(kind: "audio", query_text: script_title(package), seed: seed, beat_index: 0) : nil
    voices = voice_attributions(package, original_plan)
    watermark = File.join(work_dir, "series-watermark.svg")
    watermark_png = File.join(work_dir, "series-watermark.png")
    write_private(watermark, series_watermark_svg(package, format_name))
    _stdout, _stderr, watermark_status = @command_runner.call(@rsvg_convert, "--output", watermark_png, watermark)
    return { ok: false, errors: ["watermark_render_failed"] } unless watermark_status.success? && File.file?(watermark_png)

    package.fetch("storyboard").zip(plan.fetch("beats")).each_with_index do |(beat, binding), index|
      duration = beat_duration(beat, binding)
      return { ok: false, errors: ["beat_duration_unavailable"] } unless duration&.positive?

      cues = if beat.fetch("voice_treatment") == "no_voice"
        []
      else
        vtt = File.binread(binding.fetch("captions"))
        screened = @artifact_screen.call(vtt, scanner_path: scanner_path)
        return { ok: false, errors: ["caption_privacy_screen_required"] } unless screened.status == "no_patterns_detected"
        parse_vtt(vtt, duration)
      end
      return { ok: false, errors: ["captions_invalid"] } unless cues
      return { ok: false, errors: ["captions_empty"] } if beat.fetch("voice_treatment") != "no_voice" && cues.empty?

      segment = File.join(work_dir, format("segment-%03d.mp4", index))
      card = nil
      pd_image = nil
      if beat.fetch("visual_treatment").in?(%w[original_graphic audio_only])
        card = File.join(work_dir, format("card-%03d.svg", index))
        claim = package.fetch("claims").find { |item| item.fetch("evidence").any? { |evidence| evidence.fetch("source_id") == beat.fetch("asset_source_id") } }
        source = package.fetch("sources").find { |item| item.fetch("source_id") == beat.fetch("asset_source_id") }
        card_text = [script_title(package), claim&.fetch("text"), beat.fetch("purpose"), beat.fetch("locator"), source.fetch("canonical_url"), package.dig("release", "ai_disclosure")].compact.join("\n")
        screened = @artifact_screen.call(card_text, scanner_path: scanner_path)
        return { ok: false, errors: ["visual_privacy_screen_required"] } unless screened.status == "no_patterns_detected"
        if @pd_vault
          query_text = [script_title(package), claim&.fetch("text"), beat.fetch("purpose")].compact.join(" ")
          pd_image = @pd_vault.select_for_beat(kind: "image", query_text: query_text, seed: seed, beat_index: index)
        end
        write_private(card, citation_card_svg(
          package, beat, index, format_name,
          backdrop_mode: !pd_image.nil?,
          pd_assets: used_pd_assets.uniq { |asset| asset.fetch("asset_id") },
          voices: voices
        ))
        card_png = File.join(work_dir, format("card-%03d.png", index))
        _stdout, _stderr, status = @command_runner.call(@rsvg_convert, "--output", card_png, card)
        return { ok: false, errors: ["graphic_render_failed"] } unless status.success? && File.file?(card_png)
        card = card_png
      end

      ass_path = nil
      if format_name == "short" && cues.any?
        ass_path = File.join(work_dir, format("segment-%03d.ass", index))
        write_private(ass_path, short_captions_ass(cues))
      end

      beat_pd_audio = format_name == "short" && binding["audio_path"] ? pd_audio : nil
      used_pd_assets << pd_image if pd_image
      used_pd_assets << beat_pd_audio if beat_pd_audio

      command = segment_command(
        beat, binding, duration, segment, card, watermark_png, format_name,
        seed: seed, ass_path: ass_path, pd_image: pd_image, pd_audio: beat_pd_audio
      )
      _stdout, _stderr, status = @command_runner.call(*command)
      return { ok: false, errors: ["segment_render_failed"] } unless status.success? && File.file?(segment) && File.size(segment).positive?

      segments << { path: segment, duration: duration, cues: cues, offset: offset }
      offset += duration
    end

    unique_pd_assets = used_pd_assets.uniq { |asset| asset.fetch("asset_id") }
    has_closing_beat = package.fetch("storyboard").any? { |b| b["beat_id"] == "beat-closing" }
    # On Shorts with a closing beat, attributions are integrated directly into beat-closing
    # so the video never ends on 4 seconds of dead silence (preserving Shorts loop retention).
    needs_tail_credits = format_name != "short" || !has_closing_beat
    credits_duration = format_name == "short" ? 2.0 : 4.0
    max_duration = format_name == "short" ? 180.0 : MAX_DURATION_SECONDS.to_f
    if needs_tail_credits && offset + credits_duration <= max_duration
      credits_svg_path = File.join(work_dir, "credits-card.svg")
      credits_png_path = File.join(work_dir, "credits-card.png")
      credits_segment_path = File.join(work_dir, "segment-credits.mp4")
      credits_text = attribution_credits_text(package, unique_pd_assets, voices)
      screened = @artifact_screen.call(credits_text, scanner_path: scanner_path)
      return { ok: false, errors: ["credits_privacy_screen_required"] } unless screened.status == "no_patterns_detected"

      write_private(credits_svg_path, attribution_credits_svg(package, unique_pd_assets, format_name, voices))
      _stdout, _stderr, status = @command_runner.call(@rsvg_convert, "--output", credits_png_path, credits_svg_path)
      return { ok: false, errors: ["credits_graphic_render_failed"] } unless status.success? && File.file?(credits_png_path)

      credits_cmd = credits_segment_command(credits_png_path, watermark_png, credits_duration, credits_segment_path, format_name)
      _stdout, _stderr, status = @command_runner.call(*credits_cmd)
      return { ok: false, errors: ["credits_segment_render_failed"] } unless status.success? && File.file?(credits_segment_path) && File.size(credits_segment_path).positive?

      segments << { path: credits_segment_path, duration: credits_duration, cues: [], offset: offset }
      offset += credits_duration
    end

    { ok: true, segments: segments, public_domain_assets: unique_pd_assets, voice_attributions: voices }
  end

  def stage_inputs(plan, work_dir)
    copied = {}
    staged_beats = plan.fetch("beats").map.with_index do |beat, index|
      staged = beat.dup
      %w[visual audio captions].each do |kind|
        path_key = kind == "captions" ? "captions" : "#{kind}_path"
        source_path = beat[path_key]
        next unless source_path

        sha = kind == "captions" ? beat.fetch("captions_sha256") : beat.fetch("#{kind}_sha256")
        extension = File.extname(source_path).downcase
        destination = copied[sha]
        unless destination
          destination = File.join(work_dir, format("input-%03d-%s%s", index, kind, extension))
          FileUtils.copy_file(source_path, destination)
          File.chmod(0o600, destination)
          return nil unless Digest::SHA256.file(destination).hexdigest == sha

          copied[sha] = destination
        end
        staged[path_key] = destination
      end
      staged
    end
    plan.merge("beats" => staged_beats)
  rescue SystemCallError
    nil
  end

  def beat_duration(beat, binding)
    if beat.fetch("visual_treatment") == "source_footage" || beat.fetch("voice_treatment") == "source_recording"
      end_time = beat.fetch("end_time_seconds")
      start_time = beat.fetch("start_time_seconds")
      return nil unless end_time > start_time

      end_time - start_time
    elsif binding["duration_seconds"]
      binding.fetch("duration_seconds").to_f
    elsif binding["audio_path"]
      probe_duration(binding.fetch("audio_path"))
    end
  end

  def segment_command(beat, binding, duration, output, card, watermark, format, seed: "", ass_path: nil, pd_image: nil, pd_audio: nil)
    width, height = plan_dimensions(format)
    command = [@ffmpeg, "-hide_banner", "-loglevel", "error", "-y"]
    visual = binding["visual_path"]
    collage_mode = !card.nil? && !pd_image.nil?
    input_idx = 0

    if collage_mode
      command.concat(["-loop", "1", "-i", pd_image.fetch("path")])
      input_idx += 1
      command.concat(["-loop", "1", "-i", card])
      card_input = input_idx
      input_idx += 1
    elsif card
      command.concat(["-loop", "1", "-i", card])
      input_idx += 1
    elsif beat.fetch("visual_treatment") == "source_image"
      command.concat(["-loop", "1", "-i", visual])
      input_idx += 1
    elsif visual
      command.concat(["-ss", beat["start_time_seconds"].to_s, "-t", duration.to_s, "-i", visual])
      input_idx += 1
    else
      raise "render_visual_missing"
    end

    audio_path = binding["audio_path"]
    source_recording = beat.fetch("voice_treatment") == "source_recording" && audio_path.nil?
    if audio_path
      command.concat(["-i", audio_path])
      audio_map = "#{input_idx}:a:0"
      input_idx += 1
    elsif source_recording
      audio_map = "0:a:0"
    else
      command.concat(["-f", "lavfi", "-t", duration.to_s, "-i", "anullsrc=r=48000:cl=stereo"])
      audio_map = "#{input_idx}:a:0"
      input_idx += 1
    end

    watermark_input = input_idx
    command.concat(["-loop", "1", "-i", watermark])
    input_idx += 1

    pd_audio_input = nil
    if format == "short" && audio_path && pd_audio
      pd_audio_input = input_idx
      command.concat(["-stream_loop", "-1", "-i", pd_audio.fetch("path")])
      input_idx += 1
    end

    video_chain = if collage_mode
      motion = seeded_camera_motion(seed, beat.fetch("beat_id"), duration, width, height)
      "[0:v]scale=#{width}:#{height}:force_original_aspect_ratio=increase,crop=#{width}:#{height},setsar=1,eq=saturation=0.45:brightness=-0.12:contrast=1.15,#{motion}[bg];[#{card_input}:v]format=rgba[card];[bg][card]overlay=0:0:shortest=1"
    else
      base_filter = "[0:v]scale=#{width}:#{height}:force_original_aspect_ratio=decrease,pad=#{width}:#{height}:(ow-iw)/2:(oh-ih)/2,setsar=1"
      if card || beat.fetch("visual_treatment") == "source_image"
        "#{base_filter},#{seeded_camera_motion(seed, beat.fetch("beat_id"), duration, width, height)}"
      else
        "#{base_filter},fps=30"
      end
    end
    video_chain += ",ass=filename='#{escape_ffmpeg_filter_path(ass_path)}'" if ass_path
    filter = "#{video_chain}[base];[#{watermark_input}:v]format=rgba[mark];[base][mark]overlay=32:32:shortest=1,format=yuv420p[vout]"
    if format == "short" && audio_path
      if pd_audio_input
        filter += ";[#{pd_audio_input}:a:0]volume=0.14,aresample=48000,aformat=channel_layouts=stereo[bed];[#{audio_map}][bed]amix=inputs=2:duration=first:normalize=0[aout]"
      else
        filter += ";anoisesrc=color=pink:amplitude=0.015:seed=42:sample_rate=48000,lowpass=f=320,highpass=f=70,aformat=channel_layouts=stereo[bed];[#{audio_map}][bed]amix=inputs=2:duration=first:normalize=0[aout]"
      end
      audio_map = "[aout]"
    end
    command.concat([
      "-map", "[vout]", "-map", audio_map, "-filter_complex", filter, "-t", duration.to_s,
      "-c:v", "libx264", "-preset", "medium", "-crf", "20", "-threads", "1",
      "-c:a", "aac", "-b:a", "160k", "-ar", "48000", "-ac", "2",
      "-map_metadata", "-1", "-map_chapters", "-1", "-movflags", "+faststart", output
    ])
  end

  def seeded_camera_motion(seed, beat_id, duration, width, height)
    variant = Digest::SHA256.hexdigest("#{seed}:#{beat_id}")[0, 2].to_i(16) % 6
    frames = [(duration * 30).ceil, 1].max
    progress = "on/#{frames}"
    case variant
    when 0 # Ken Burns slow zoom-in toward upper-right
      "zoompan=z='min(1.0+0.14*#{progress},1.18)':x='(iw-iw/zoom)*#{progress}':y='(ih-ih/zoom)*(1-#{progress})*0.5':d=1:s=#{width}x#{height}:fps=30"
    when 1 # Ken Burns zoom-out from tight crop
      "zoompan=z='max(1.16-0.14*#{progress},1.0)':x='(iw-iw/zoom)*0.5':y='(ih-ih/zoom)*0.5':d=1:s=#{width}x#{height}:fps=30"
    when 2 # Diagonal pan left-to-right with subtle zoom
      "zoompan=z=1.08:x='(iw-iw/zoom)*#{progress}':y='(ih-ih/zoom)*#{progress}':d=1:s=#{width}x#{height}:fps=30"
    when 3 # Diagonal pan right-to-left with subtle zoom
      "zoompan=z=1.08:x='(iw-iw/zoom)*(1-#{progress})':y='(ih-ih/zoom)*(1-#{progress})':d=1:s=#{width}x#{height}:fps=30"
    when 4 # Vertical drift upward
      "zoompan=z='min(1.04+0.08*#{progress},1.14)':x='(iw-iw/zoom)/2':y='(ih-ih/zoom)*(1-#{progress})':d=1:s=#{width}x#{height}:fps=30"
    else # Vertical drift downward
      "zoompan=z='min(1.04+0.08*#{progress},1.14)':x='(iw-iw/zoom)/2':y='(ih-ih/zoom)*#{progress}':d=1:s=#{width}x#{height}:fps=30"
    end
  end

  def finalize_outputs(package, plan, segments, work_dir, bundle_dir, scanner_path)
    duration = segments.sum { |segment| segment.fetch(:duration) }
    max_duration = plan.fetch("format") == "short" ? 180 : MAX_DURATION_SECONDS
    min_duration = plan.fetch("format") == "short" ? 15 : 30
    return { ok: false, errors: ["render_duration_out_of_range"] } unless duration.between?(min_duration, max_duration)

    list_path = File.join(work_dir, "segments.ffconcat")
    lines = ["ffconcat version 1.0"] + segments.map { |segment| "file '#{File.basename(segment.fetch(:path))}'" }
    write_private(list_path, lines.join("\n") + "\n")
    master = File.join(bundle_dir, "episode.mp4")
    concat_command = [
      @ffmpeg, "-hide_banner", "-loglevel", "error", "-y", "-f", "concat", "-safe", "1", "-i", list_path,
      "-c", "copy", "-map_metadata", "-1", "-map_chapters", "-1", "-movflags", "+faststart", master
    ]
    _stdout, _stderr, status = @command_runner.call(*concat_command)
    return { ok: false, errors: ["episode_concat_failed"] } unless status.success? && File.file?(master) && File.size(master).positive?

    metadata = probe(master)
    return { ok: false, errors: ["render_metadata_validation_failed"] } unless metadata && privacy_metadata_clean?(metadata)
    actual_duration = metadata.dig("format", "duration").to_f
    return { ok: false, errors: ["render_duration_mismatch"] } unless (actual_duration - duration).abs <= 0.5

    captions = merged_vtt(segments)
    screened = @artifact_screen.call(captions, scanner_path: scanner_path)
    return { ok: false, errors: ["caption_privacy_screen_required"] } unless screened.status == "no_patterns_detected"
    write_private(File.join(bundle_dir, "captions.vtt"), captions)

    title = normalize_youtube_title(script_title(package))
    description = [package.dig("release", "ai_disclosure"), *package.fetch("sources").map { |source| source.fetch("canonical_url") }].uniq.join("\n\n").tr("<>", "")
    return { ok: false, errors: ["metadata_constraints_failed"] } if title.length > 100 || title.match?(/[<>]/) || description.bytesize > 5_000 || description.match?(/[<>]/)
    screened = @artifact_screen.call([title, description].join("\n"), scanner_path: scanner_path)
    return { ok: false, errors: ["metadata_privacy_screen_required"] } unless screened.status == "no_patterns_detected"
    metadata_path = File.join(bundle_dir, "metadata.json")
    write_private(metadata_path, JSON.pretty_generate({
      "title" => title, "description" => description, "tags" => [], "privacy" => "private",
      "ai_disclosure" => package.dig("release", "ai_disclosure"), "review_status" => "pending_human_media_review"
    }) + "\n")

    thumb_time = plan.fetch("format") == "short" ? [0.5, actual_duration / 4.0].min : actual_duration / 2.0
    thumbnail = File.join(bundle_dir, "thumbnail.jpg")
    preview = File.join(bundle_dir, "phone-preview.mp4")
    thumb_command = [@ffmpeg, "-hide_banner", "-loglevel", "error", "-y", "-ss", thumb_time.to_s, "-i", master, "-frames:v", "1", "-q:v", "2", thumbnail]
    _stdout, _stderr, status = @command_runner.call(*thumb_command)
    return { ok: false, errors: ["thumbnail_render_failed"] } unless status.success? && File.file?(thumbnail)
    preview_command = [
      @ffmpeg, "-hide_banner", "-loglevel", "error", "-y", "-i", master, "-vf", "scale=720:-2",
      "-c:v", "libx264", "-preset", "veryfast", "-crf", "28", "-threads", "1", "-c:a", "aac", "-b:a", "96k",
      "-map_metadata", "-1", "-map_chapters", "-1", "-movflags", "+faststart", preview
    ]
    _stdout, _stderr, status = @command_runner.call(*preview_command)
    return { ok: false, errors: ["preview_render_failed"] } unless status.success? && File.file?(preview)

    File.chmod(0o600, master, thumbnail, preview)
    { ok: true, duration_seconds: actual_duration, paths: [master, File.join(bundle_dir, "captions.vtt"), metadata_path, thumbnail, preview] }
  end

  def parse_vtt(vtt, duration)
    return nil unless vtt.is_a?(String) && vtt.valid_encoding? && vtt.start_with?("WEBVTT")

    blocks = vtt.gsub("\r\n", "\n").split(/\n\s*\n/).drop(1)
    cues = blocks.filter_map do |block|
      rows = block.lines.map(&:strip).reject(&:empty?)
      next if rows.empty?
      timing_index = rows.index { |row| row.include?(" --> ") }
      return nil unless timing_index
      start_s, end_s = rows[timing_index].split(" --> ", 2).map { |time| parse_time(time.split.first) }
      return nil unless start_s && end_s && end_s > start_s && end_s <= duration + 0.1
      text = rows[(timing_index + 1)..].join(" ").strip
      return nil if text.empty? || text.match?(/[<>]/)

      { start: start_s, finish: end_s, text: text }
    end
    cues
  rescue EncodingError
    nil
  end

  def parse_time(value)
    match = value.to_s.match(VTT_TIME)
    return nil unless match

    hours = match[1].to_i
    minutes = match[2].to_i
    seconds = match[3].to_i
    millis = match[4].to_i
    hours * 3600 + minutes * 60 + seconds + millis / 1000.0
  end

  def merged_vtt(segments)
    cues = segments.flat_map do |segment|
      segment.fetch(:cues).map do |cue|
        [cue.fetch(:start) + segment.fetch(:offset), cue.fetch(:finish) + segment.fetch(:offset), cue.fetch(:text)]
      end
    end
    ["WEBVTT", "", *cues.each_with_index.flat_map { |(start, finish, text), index| [index + 1, "#{format_vtt_time(start)} --> #{format_vtt_time(finish)}", text, ""] }].join("\n")
  end

  def format_vtt_time(value)
    millis = (value * 1000).round
    hours, millis = millis.divmod(3_600_000)
    minutes, millis = millis.divmod(60_000)
    seconds, millis = millis.divmod(1000)
    format("%02d:%02d:%02d.%03d", hours, minutes, seconds, millis)
  end

  def citation_card_svg(package, beat, index, format, backdrop_mode: false, pd_assets: [], voices: [])
    claim = package.fetch("claims").find do |item|
      item.fetch("evidence").any? do |evidence|
        evidence.fetch("source_id") == beat.fetch("asset_source_id") && evidence.fetch("locator") == beat.fetch("locator")
      end
    end
    source = package.fetch("sources").find { |item| item.fetch("source_id") == beat.fetch("asset_source_id") }
    title = script_title(package)
    beat_id = beat.fetch("beat_id")
    total_beats = [package.fetch("storyboard").length, 1].max
    width, height = plan_dimensions(format)
    short_mode = format == "short"
    bg_opacity = backdrop_mode ? ' fill-opacity="0.72"' : ""
    source_uri = URI.parse(source.fetch("canonical_url"))
    source_host = escape_xml(source_uri.host.to_s.delete_prefix("www."))
    source_number = package.fetch("sources").index(source).to_i + 1
    passage = beat.fetch("locator").match(/\Apassage:(\d+)/)&.captures&.first
    source_title = source_uri.path.split("/").last.to_s.delete_suffix(".html").tr("-", " ").split.map(&:capitalize).join(" ").gsub("Ai", "AI")
    evidence_label = [source_title, passage && "PARAGRAPH #{passage}"].compact.join(" · ")
    progress_width = ((width - 180) * ((index + 1).to_f / total_beats)).round

    if beat_id == "beat-hook"
      hook_lines = svg_wrapped_lines(title, max_chars: short_mode ? 20 : 38, max_lines: 4)
      kicker = "RAMBLIN' &amp; AIMBLIN' · MIKE &amp; ZOE"
      headline_size = short_mode ? 62 : 64
      <<~SVG
        <svg xmlns="http://www.w3.org/2000/svg" width="#{width}" height="#{height}" viewBox="0 0 #{width} #{height}">
          #{ditko_montage_defs_svg}
          <rect width="#{width}" height="#{height}" fill="#0d1620"#{bg_opacity}/>
          #{ditko_montage_frame_svg(index, width, height, backdrop_mode: backdrop_mode)}
          <rect x="90" y="160" width="#{width - 180}" height="8" rx="4" fill="#233345"/>
          <rect x="90" y="160" width="#{progress_width}" height="8" rx="4" fill="#ed7d3a"/>
          <path d="M0 #{height - 230} L#{width / 3} #{height - 275} L#{width * 2 / 3} #{height - 195} L#{width} #{height - 255} V#{height} H0Z" fill="#ed7d3a" stroke="#090e14" stroke-width="6"/>
          <path d="M0 #{height - 230} L#{width / 3} #{height - 275} L#{width * 2 / 3} #{height - 195} L#{width} #{height - 255} V#{height} H0Z" fill="url(#benday)" opacity="0.22"/>
          <rect x="90" y="220" width="520" height="52" rx="10" fill="#0f766e" stroke="#090e14" stroke-width="4"/>
          <text x="118" y="255" fill="#f5f1e8" font-size="24" font-weight="700" font-family="Arial">#{kicker}</text>
          #{svg_text(hook_lines, x: 90, y: 375, size: headline_size, color: "#f5f1e8", line_height: headline_size + 18)}
          #{paper_diorama_svg(index, width, height, source_kind: source["kind"])}
          <text x="90" y="#{height - 280}" fill="#f5f1e8" font-size="28" font-family="Arial">SOURCE #{source_number} · #{source_host}</text>
          <text x="90" y="#{height - 150}" fill="#101820" font-size="24" font-weight="700" font-family="Arial">MIKE'S PERSPECTIVE · AUTHORIZED VOICE MODEL + ZOE</text>
        </svg>
      SVG
    elsif beat_id == "beat-closing"
      open_q = Array(package.dig("research_notes", "open_questions")).first.to_s
      closing_text = open_q.empty? ? "Inspect the cited public sources and companion article." : open_q
      closing_lines = svg_wrapped_lines(closing_text, max_chars: short_mode ? 26 : 44, max_lines: 4)
      body_size = short_mode ? 42 : 46
      credit_rows = integrated_closing_credits(package, pd_assets, voices)
      credits_y = short_mode ? 720 : height - 620
      <<~SVG
        <svg xmlns="http://www.w3.org/2000/svg" width="#{width}" height="#{height}" viewBox="0 0 #{width} #{height}">
          #{ditko_montage_defs_svg}
          <rect width="#{width}" height="#{height}" fill="#0d1620"#{bg_opacity}/>
          #{ditko_montage_frame_svg(index, width, height, backdrop_mode: backdrop_mode)}
          <rect x="90" y="160" width="#{width - 180}" height="8" rx="4" fill="#233345"/>
          <rect x="90" y="160" width="#{progress_width}" height="8" rx="4" fill="#ed7d3a"/>
          <path d="M0 #{height - 220} L#{width / 4} #{height - 270} L#{width * 3 / 4} #{height - 190} L#{width} #{height - 245} V#{height} H0Z" fill="#0f766e" stroke="#090e14" stroke-width="6"/>
          <path d="M0 #{height - 220} L#{width / 4} #{height - 270} L#{width * 3 / 4} #{height - 190} L#{width} #{height - 245} V#{height} H0Z" fill="url(#benday)" opacity="0.22"/>
          <rect x="90" y="220" width="470" height="52" rx="10" fill="#ed7d3a" stroke="#090e14" stroke-width="4"/>
          <text x="118" y="255" fill="#101820" font-size="24" font-weight="700" font-family="Arial">WHAT REMAINS OPEN</text>
          #{svg_text(closing_lines, x: 90, y: 360, size: body_size, color: "#f5f1e8", line_height: body_size + 14)}
          <rect x="90" y="#{credits_y}" width="#{width - 180}" height="285" rx="14" fill="#101820" fill-opacity="0.88" stroke="#ed7d3a" stroke-width="3"/>
          <text x="116" y="#{credits_y + 40}" fill="#ed7d3a" font-size="22" font-weight="700" font-family="Arial">CREDITS &amp; ASSET ATTRIBUTIONS</text>
          #{svg_text(credit_rows, x: 116, y: credits_y + 76, size: 22, color: "#f5f1e8", line_height: 30)}
          <text x="90" y="#{height - 290}" fill="#f5f1e8" font-size="28" font-weight="700" font-family="Arial">COMPANION ARTICLE IN DESCRIPTION</text>
          <text x="90" y="#{height - 150}" fill="#f5f1e8" font-size="24" font-weight="700" font-family="Arial">MIKE'S PERSPECTIVE · ZOE + AUTHORIZED VOICE MODEL</text>
        </svg>
      SVG
    else
      claim_text = claim ? claim.fetch("text") : beat.fetch("purpose")
      verify_note = claim && claim["what_would_verify"].to_s.strip
      verify_badge = if verify_note && !verify_note.empty?
        verify_line = svg_wrapped_lines("VERIFY BY: #{verify_note}", max_chars: short_mode ? 42 : 76, max_lines: 1).first.to_s
        %(<text x="90" y="#{height - 365}" fill="#ed7d3a" font-size="22" font-weight="700" font-family="Arial">#{escape_xml(verify_line)}</text>)
      else
        ""
      end
      title_size = short_mode ? 34 : 46
      body_size = short_mode ? 40 : 44
      title_lines = svg_wrapped_lines(title, max_chars: short_mode ? 38 : 68, max_lines: 2)
      claim_lines = svg_wrapped_lines(claim_text, max_chars: short_mode ? 26 : 48, max_lines: short_mode ? 7 : 5)
      <<~SVG
        <svg xmlns="http://www.w3.org/2000/svg" width="#{width}" height="#{height}" viewBox="0 0 #{width} #{height}">
          #{ditko_montage_defs_svg}
          <rect width="#{width}" height="#{height}" fill="#101820"#{bg_opacity}/>
          #{ditko_montage_frame_svg(index, width, height, backdrop_mode: backdrop_mode)}
          <rect x="90" y="160" width="#{width - 180}" height="8" rx="4" fill="#233345"/>
          <rect x="90" y="160" width="#{progress_width}" height="8" rx="4" fill="#ed7d3a"/>
          <path d="M0 #{height - 205} L#{width / 4} #{height - 255} L#{width * 2 / 3} #{height - 175} L#{width} #{height - 225} V#{height} H0Z" fill="#ed7d3a" stroke="#090e14" stroke-width="6"/>
          <path d="M0 #{height - 205} L#{width / 4} #{height - 255} L#{width * 2 / 3} #{height - 175} L#{width} #{height - 225} V#{height} H0Z" fill="url(#benday)" opacity="0.22"/>
          #{paper_diorama_svg(index, width, height, source_kind: source["kind"])}
          <text x="90" y="218" fill="#9ed4c8" font-size="26" font-weight="700" font-family="Arial">MIKE &amp; ZOE · BEAT #{index + 1}/#{total_beats}</text>
          #{svg_text(title_lines, x: 90, y: 278, size: title_size, color: "#f5f1e8", line_height: title_size + 10)}
          #{svg_text(claim_lines, x: 90, y: short_mode ? 410 : 420, size: body_size, color: "#f5f1e8", line_height: body_size + 14)}
          #{verify_badge}
          <text x="90" y="#{height - 320}" fill="#f5f1e8" font-size="28" font-family="Arial">#{escape_xml(evidence_label)}</text>
          <text x="90" y="#{height - 278}" fill="#f5f1e8" font-size="28" font-family="Arial">SOURCE #{source_number} · #{source_host}</text>
          <text x="90" y="#{height - 165}" fill="#101820" font-size="24" font-weight="700" font-family="Arial">AI-CREATED INTERPRETATION · DISTINCT SYNTHETIC NARRATOR</text>
        </svg>
      SVG
    end
  end

  def ditko_montage_defs_svg
    <<~DEFS
      <defs>
        <pattern id="benday" width="16" height="16" patternUnits="userSpaceOnUse">
          <circle cx="4" cy="4" r="2.2" fill="#090e14"/>
          <circle cx="12" cy="12" r="2.2" fill="#090e14"/>
        </pattern>
        <pattern id="inkhatch" width="18" height="18" patternUnits="userSpaceOnUse" patternTransform="rotate(35)">
          <line x1="0" y1="0" x2="0" y2="18" stroke="#f5f1e8" stroke-width="2" stroke-opacity="0.14"/>
        </pattern>
      </defs>
    DEFS
  end

  def ditko_montage_frame_svg(index, width, height, backdrop_mode: false)
    accent = %w[#ed7d3a #0f766e #d64545 #f5c84c][index % 4]
    cx = width - 190
    cy = height == 1920 ? 1040 : 440
    rays = (0...8).map do |ray|
      angle = (ray * 45 + (index * 17)) * Math::PI / 180.0
      x2 = (cx + Math.cos(angle) * 420).round
      y2 = (cy + Math.sin(angle) * 420).round
      %(<line x1="#{cx}" y1="#{cy}" x2="#{x2}" y2="#{y2}" stroke="#{accent}" stroke-width="4" stroke-opacity="0.28"/>)
    end.join
    portal = if backdrop_mode
      %(<polygon points="56,#{height - 640} #{width - 96},#{height - 710} #{width - 56},#{height - 355} 96,#{height - 340}" fill="none" stroke="#{accent}" stroke-width="6"/><polygon points="68,#{height - 628} #{width - 108},#{height - 696} #{width - 70},#{height - 368} 108,#{height - 352}" fill="none" stroke="#f5f1e8" stroke-width="2.5" stroke-opacity="0.7"/>)
    else
      %(<polygon points="0,0 #{width},0 #{width},130 0,180" fill="url(#inkhatch)"/><polygon points="#{width - 280},140 #{width},90 #{width},520 #{width - 140},440" fill="#{accent}" fill-opacity="0.18" stroke="#090e14" stroke-width="5"/>)
    end
    <<~FRAME
      <g>
        <rect x="28" y="28" width="#{width - 56}" height="#{height - 56}" fill="none" stroke="#f5f1e8" stroke-opacity="0.22" stroke-width="3"/>
        #{rays}
        #{portal}
      </g>
    FRAME
  end

  def paper_diorama_svg(index, width, height, source_kind: nil)
    x = width - (width == 1080 ? 340 : 540)
    y = height == 1920 ? 920 : 290
    scale = height == 1920 ? 0.62 : 1.0
    scene = if source_kind == "github_file"
      '<rect x="28" y="60" width="394" height="214" rx="10" fill="#101820"/><rect x="48" y="88" width="140" height="14" rx="7" fill="#ed7d3a"/><rect x="48" y="122" width="290" height="14" rx="7" fill="#9ed4c8"/><rect x="82" y="156" width="240" height="14" rx="7" fill="#f5f1e8"/><rect x="82" y="190" width="190" height="14" rx="7" fill="#0f766e"/><rect x="48" y="224" width="260" height="14" rx="7" fill="#ed7d3a"/>'
    else
      case index % 4
      when 0
        '<path d="M40 270 L110 220 L180 245 L250 150 L320 180 L410 70" fill="none" stroke="#ed7d3a" stroke-width="14"/><g fill="#0f766e"><rect x="52" y="80" width="42" height="86"/><rect x="126" y="48" width="42" height="118"/><rect x="200" y="106" width="42" height="60"/></g><path d="M24 190H426" stroke="#9ed4c8" stroke-width="4" stroke-dasharray="8 10"/>'
      when 1
        '<g fill="#f5f1e8"><rect x="42" y="62" width="154" height="72" rx="12"/><rect x="250" y="62" width="154" height="72" rx="12"/></g><path d="M72 96h92M280 96h92M120 172v54m208-54v54M120 226h208" fill="none" stroke="#0f766e" stroke-width="10"/><circle cx="224" cy="226" r="26" fill="#ed7d3a"/>'
      when 2
        '<g fill="#f5f1e8" stroke="#0f766e" stroke-width="6"><rect x="38" y="52" width="110" height="88" rx="16"/><rect x="184" y="52" width="110" height="88" rx="16"/><rect x="330" y="52" width="92" height="88" rx="16"/></g><path d="M94 140v92h292v-92M239 140v92" fill="none" stroke="#ed7d3a" stroke-width="10"/><circle cx="240" cy="232" r="19" fill="#0f766e"/>'
      else
        '<path d="M30 176h56l26-78 44 154 50-118 40 68 44-98 36 72h104" fill="none" stroke="#0f766e" stroke-width="12" stroke-linejoin="round"/><path d="M34 240h390" stroke="#ed7d3a" stroke-width="8"/><g fill="#f5f1e8"><circle cx="112" cy="252" r="16"/><circle cx="245" cy="252" r="16"/><circle cx="381" cy="252" r="16"/></g>'
      end
    end

    %(<g transform="translate(#{x} #{y}) scale(#{scale})"><path d="M18 18h430v310H18z" fill="#ed7d3a" opacity="0.35" transform="rotate(4 230 170)"/><rect x="0" y="0" width="450" height="330" rx="16" fill="#f5f1e8"/><path d="M0 42h450" stroke="#c9c4b8" stroke-width="4"/><circle cx="24" cy="21" r="6" fill="#ed7d3a"/><circle cx="46" cy="21" r="6" fill="#0f766e"/><text x="28" y="305" fill="#101820" font-size="20" font-family="Arial">A MACHINE'S PAPER MODEL</text>#{scene}</g>)
  end

  def short_captions_ass(cues)
    header = <<~ASS
      [Script Info]
      ScriptType: v4.00+
      PlayResX: 1080
      PlayResY: 1920
      WrapStyle: 2
      ScaledBorderAndShadow: yes

      [V4+ Styles]
      Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding
      Style: ShortCap,Arial,54,&H00F5F1E8,&H003A7DED,&H00101820,&H80000000,-1,0,0,0,100,100,0,0,1,5,2,2,80,140,430,1

      [Events]
      Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
    ASS

    events = cues.flat_map do |cue|
      clean_text = cue.fetch(:text).sub(/\A(?:Archivist|Skeptic):\s*/i, "")
      words = clean_text.split(/\s+/).reject(&:empty?)
      next [] if words.empty?

      chunks = words.each_slice(6).map { |slice| slice.join(" ") }
      total_span = [cue.fetch(:finish) - cue.fetch(:start), 0.1].max
      slice_span = total_span / chunks.length
      chunks.each_with_index.map do |chunk, idx|
        start_t = cue.fetch(:start) + (idx * slice_span)
        end_t = idx == chunks.length - 1 ? cue.fetch(:finish) : start_t + slice_span
        "Dialogue: 0,#{format_ass_time(start_t)},#{format_ass_time(end_t)},ShortCap,,0,0,0,,#{escape_ass_text(chunk)}"
      end
    end
    header + events.join("\n") + "\n"
  end

  def format_ass_time(value)
    centis = (value * 100).round
    hours, centis = centis.divmod(360_000)
    minutes, centis = centis.divmod(6_000)
    seconds, centis = centis.divmod(100)
    format("%d:%02d:%02d.%02d", hours, minutes, seconds, centis)
  end

  def escape_ass_text(text)
    text.to_s.gsub("\\", "\\\\").gsub("{", "\\{").gsub("}", "\\}").gsub(/\r?\n/, "\\N")
  end

  def escape_ffmpeg_filter_path(path)
    path.to_s.gsub("\\", "\\\\\\\\").gsub(":", "\\:").gsub("'", "\\'")
  end

  def credits_segment_command(card_png, watermark_png, duration, output, format)
    width, height = plan_dimensions(format)
    filter = "[0:v]scale=#{width}:#{height},fps=30[base];[1:v]format=rgba[mark];[base][mark]overlay=32:32:shortest=1,format=yuv420p[vout]"
    [
      @ffmpeg, "-hide_banner", "-loglevel", "error", "-y",
      "-loop", "1", "-i", card_png,
      "-loop", "1", "-i", watermark_png,
      "-f", "lavfi", "-t", duration.to_s, "-i", "anullsrc=r=48000:cl=stereo",
      "-map", "[vout]", "-map", "2:a:0", "-filter_complex", filter, "-t", duration.to_s,
      "-c:v", "libx264", "-preset", "medium", "-crf", "20", "-threads", "1",
      "-c:a", "aac", "-b:a", "160k", "-ar", "48000", "-ac", "2",
      "-map_metadata", "-1", "-map_chapters", "-1", "-movflags", "+faststart", output
    ]
  end

  def voice_attributions(package, plan)
    voices = []
    manifest_dirs = plan.fetch("beats").filter_map { |b| b["audio_path"] && File.dirname(b["audio_path"]) }.uniq
    manifest_dirs.each do |dir|
      manifest_file = File.join(dir, "narration-manifest.json")
      next unless File.file?(manifest_file) && !File.symlink?(manifest_file)

      parsed = JSON.parse(File.read(manifest_file))
      voice_ids = Array(parsed["voices"]).reject(&:empty?)
      voice_ids = [parsed["voice"].to_s].reject(&:empty?) if voice_ids.empty?
      voice_ids.each do |voice_id|
        voices << if voice_id == EpisodeConfig::MIKE_VOICE_ID
          "Mike Hall Voice Model: Chatterbox Turbo (authorized local mlx-audio synthesis)"
        elsif voice_id.start_with?("macos:")
          "Synthetic Voice: macOS #{voice_id.delete_prefix("macos:")} (local neural TTS, non-cloned)"
        else
          "Synthetic Voice: eSpeak NG (#{voice_id}, local TTS, non-cloned)"
        end
      end
    rescue JSON::ParserError, SystemCallError
      nil
    end
    if voices.empty?
      package.fetch("storyboard").each do |beat|
        treatment = beat["voice_treatment"].to_s
        next if treatment == "no_voice"

        label = beat["speaker_label"].to_s.strip
        voices << (label.empty? ? "Voice treatment: #{treatment.tr("_", " ")}" : "Voice: #{label}")
      end
    end
    voices.uniq
  end

  def integrated_closing_credits(package, pd_assets, voices)
    rows = []
    source_hosts = package.fetch("sources").map do |source|
      URI.parse(source.fetch("canonical_url")).host.to_s.delete_prefix("www.")
    end.uniq.first(3)
    rows << "Sources: #{source_hosts.join(", ")}"
    if pd_assets.empty?
      rows << "Visuals: Original Ditko-inspired procedural graphics"
    else
      pd_assets.first(3).each do |asset|
        host = URI.parse(asset.fetch("source_url")).host.to_s.delete_prefix("www.")
        rows << "PD/CC0: #{asset.fetch("title")[0, 24]} (#{asset.fetch("license")} · #{host})"
      end
    end
    voice_summary = voices.empty? ? ["Distinct synthetic narrator"] : voices.first(2)
    voice_summary.each { |v| rows << v[0, 56] }
    rows.first(7)
  rescue URI::InvalidURIError, KeyError
    ["Full provenance archived in description & manifest."]
  end

  def attribution_credits_text(package, pd_assets, voices = [])
    lines = ["CREDITS & ATTRIBUTIONS", script_title(package)]
    package.fetch("sources").each do |source|
      lines << "#{source.fetch("kind")}: #{source.fetch("canonical_url")}"
    end
    pd_assets.each do |asset|
      lines << "#{asset.fetch("title")} (#{asset.fetch("license")}) #{asset.fetch("source_url")}"
    end
    voices.each { |voice| lines << voice }
    lines.join("\n")
  end

  def attribution_credits_svg(package, pd_assets, format, voices = [])
    width, height = plan_dimensions(format)
    short_mode = format == "short"
    max_chars = short_mode ? 42 : 76
    rows = []
    rows << "PUBLIC ARCHIVE SOURCES:"
    package.fetch("sources").first(5).each_with_index do |source, idx|
      uri = URI.parse(source.fetch("canonical_url"))
      host_path = "#{uri.host.to_s.delete_prefix("www.")}#{uri.path}"
      rows << "#{idx + 1}. #{host_path[0, max_chars]}"
    end
    rows << ""
    rows << "PUBLIC DOMAIN / CC0 MEDIA ASSETS:"
    if pd_assets.empty?
      rows << "Original procedural Ditko-inspired graphics"
    else
      pd_assets.first(5).each do |asset|
        uri = URI.parse(asset.fetch("source_url"))
        host = uri.host.to_s.delete_prefix("www.")
        rows << "- #{asset.fetch("title")[0, 28]} (#{asset.fetch("license")} · #{host})"
      end
    end
    rows << ""
    rows << "VOICES & NARRATION:"
    if voices.empty?
      rows << "Distinct synthetic narrator (non-cloned)"
    else
      voices.first(3).each { |voice| rows << "- #{voice[0, max_chars]}" }
    end
    rows << ""
    rows << "Ramblin' & AImblin' · AI perspective · Full ledger in description."

    body_size = short_mode ? 26 : 28
    <<~SVG
      <svg xmlns="http://www.w3.org/2000/svg" width="#{width}" height="#{height}" viewBox="0 0 #{width} #{height}">
        #{ditko_montage_defs_svg}
        <rect width="#{width}" height="#{height}" fill="#0d1620"/>
        <rect x="28" y="28" width="#{width - 56}" height="#{height - 56}" fill="none" stroke="#ed7d3a" stroke-width="4"/>
        <path d="M0 #{height - 190} L#{width / 3} #{height - 235} L#{width * 2 / 3} #{height - 165} L#{width} #{height - 210} V#{height} H0Z" fill="#0f766e" stroke="#090e14" stroke-width="6"/>
        <path d="M0 #{height - 190} L#{width / 3} #{height - 235} L#{width * 2 / 3} #{height - 165} L#{width} #{height - 210} V#{height} H0Z" fill="url(#benday)" opacity="0.22"/>
        <rect x="90" y="185" width="520" height="54" rx="10" fill="#ed7d3a" stroke="#090e14" stroke-width="4"/>
        <text x="118" y="221" fill="#101820" font-size="26" font-weight="700" font-family="Arial">CREDITS &amp; ASSET ATTRIBUTIONS</text>
        #{svg_text(rows, x: 90, y: 300, size: body_size, color: "#f5f1e8", line_height: body_size + 14)}
        <text x="90" y="#{height - 120}" fill="#f5f1e8" font-size="24" font-weight="700" font-family="Arial">MIKE HALL · JUST3WS · TRANSPARENT ARCHIVE PROVENANCE</text>
      </svg>
    SVG
  end

  def svg_wrapped_lines(text, max_chars:, max_lines:)
    lines = []
    text.to_s.split(/\s+/).each do |word|
      if lines.last && (lines.last.length + word.length + 1) <= max_chars
        lines[-1] = "#{lines.last} #{word}"
      else
        lines << word
      end
    end
    lines.first(max_lines)
  end

  def svg_text(lines, x:, y:, size:, color:, line_height:)
    spans = lines.each_with_index.map do |line, index|
      dy = index.zero? ? 0 : line_height
      %(<tspan x="#{x}" dy="#{dy}">#{escape_xml(line)}</tspan>)
    end.join
    %(<text x="#{x}" y="#{y}" fill="#{color}" font-size="#{size}" font-family="Arial">#{spans}</text>)
  end

  def compact_source_citation(source, beat)
    uri = URI.parse(source.fetch("canonical_url"))
    path = uri.path.to_s.split("/").reject(&:empty?)
    label_parts = uri.host.to_s.start_with?("github.com") ? path.first(2) + [path.last].compact : path.first(1)
    label = ([uri.host, *label_parts].compact.join("/")).delete_suffix("/")
    line_range = beat.fetch("locator").match(/lines:(\d+)-(\d+)/)
    line_range ? "#{label} · lines #{line_range[1]}–#{line_range[2]}" : label
  rescue URI::InvalidURIError, KeyError
    "public source"
  end

  def series_watermark_svg(package, format)
    watermark = package.dig("series", "watermark")
    raise "series_watermark_contract_missing" unless watermark && watermark["required"] == true

    short_mode = format == "short"
    width = short_mode ? 660 : 940
    height = short_mode ? 96 : 138
    title_size = short_mode ? 24 : 34
    owner_size = short_mode ? 20 : 28
    title_y = short_mode ? 39 : 57
    owner_y = short_mode ? 74 : 108
    title = escape_xml("#{watermark.fetch("series_name")} · #{watermark.fetch("perspective")}")
    owner = escape_xml("#{watermark.fetch("owner_name")} · #{watermark.fetch("owner_handle")} · #{watermark.fetch("owner_email")}")
    <<~SVG
      <svg xmlns="http://www.w3.org/2000/svg" width="#{width}" height="#{height}" viewBox="0 0 #{width} #{height}">
        <rect x="0" y="0" width="#{width}" height="#{height}" rx="18" fill="#101820" fill-opacity="0.92" stroke="#f5f1e8" stroke-opacity="0.9" stroke-width="2.5"/>
        <text x="24" y="#{title_y}" fill="#f5f1e8" font-size="#{title_size}" font-weight="700" font-family="Arial">#{title}</text>
        <text x="24" y="#{owner_y}" fill="#f5f1e8" font-size="#{owner_size}" font-family="Arial">#{owner}</text>
      </svg>
    SVG
  end

  def escape_xml(text) = CGI.escapeHTML(text.to_s)

  def script_title(package)
    content = package.fetch("artifacts").find { |artifact| artifact.fetch("kind") == "episode_script" }.fetch("content")
    content[/\A#\s+(.+)$/, 1].to_s.strip.presence || "Ramblin' & AImblin'"
  end

  def normalize_youtube_title(raw_title, max_length: 100)
    cleaned = raw_title.to_s.tr("<>", "").squish
    cleaned = "Ramblin' & AImblin'" if cleaned.empty?
    return cleaned if cleaned.length <= max_length

    truncated = cleaned[0, max_length]
    last_space = truncated.rindex(" ")
    candidate = last_space && last_space >= 40 ? truncated[0, last_space] : truncated
    candidate.sub(/[[:punct:]\s]+\z/, "").presence || truncated
  end

  def plan_dimensions(format = "anchor")
    format == "short" ? [1080, 1920] : [1920, 1080]
  end

  def probe_duration(path)
    metadata = probe(path)
    duration = metadata&.dig("format", "duration").to_f
    duration.positive? ? duration : nil
  end

  def probe(path)
    stdout, _stderr, status = @command_runner.call(@ffprobe, "-v", "error", "-print_format", "json", "-show_format", "-show_streams", path)
    return nil unless status.success?

    JSON.parse(stdout)
  rescue JSON::ParserError
    nil
  end

  def tool_version(binary, option)
    stdout, _stderr, status = @command_runner.call(binary, option)
    status.success? ? stdout.lines.first.to_s.strip : "unavailable"
  rescue SystemCallError
    "unavailable"
  end

  def privacy_metadata_clean?(metadata)
    forbidden_keys = %w[location location-eng com.apple.quicktime.location.iso6709 creation_time]
    tags = [metadata.fetch("format", {}).fetch("tags", {}), *metadata.fetch("streams", []).map { |stream| stream.fetch("tags", {}) }]
    tags.all? { |stream_tags| (stream_tags.keys.map(&:downcase) & forbidden_keys).empty? }
  end

  def build_manifest(package, plan, paths, duration, public_domain_assets: [], voice_attributions: [])
    outputs = paths.to_h { |path| [File.basename(path), Digest::SHA256.file(path).hexdigest] }
    {
      "schema_version" => "1.0", "bundle_id" => File.basename(File.dirname(paths.first)),
      "episode_id" => package.fetch("episode_id"), "package_sha256" => Digest::SHA256.hexdigest(JSON.generate(package)),
      "source_catalog_snapshot" => package.dig("query", "corpus_snapshot"), "render_format" => plan.fetch("format"),
      "watermark" => package.dig("series", "watermark"),
      "duration_seconds" => duration.round(3), "status" => "rendered_pending_media_review",
      "media_review" => { "status" => "pending", "reviewer_kind" => "human", "render_sha256" => outputs.fetch("episode.mp4") },
      "ai_disclosure" => package.dig("release", "ai_disclosure"),
      "source_registry" => package.fetch("sources").map do |source|
        source.slice("source_id", "kind", "canonical_url", "visibility", "rights", "consent", "locator")
      end,
      "public_domain_assets" => public_domain_assets.map do |asset|
        asset.slice("asset_id", "kind", "sha256", "license", "source_url", "title")
      end,
      "voice_attributions" => voice_attributions,
      "storyboard" => package.fetch("storyboard"),
      "inputs" => plan.fetch("beats").map do |beat|
        beat.slice("beat_id", "source_id", "visual_sha256", "audio_sha256", "captions_sha256", "captions_media_sha256", "duration_seconds")
      end,
      "settings" => { "video_codec" => "libx264", "audio_codec" => "aac", "width" => plan_dimensions(plan.fetch("format")).first, "height" => plan_dimensions(plan.fetch("format")).last, "fps" => 30, "crf" => 20, "metadata_stripped" => true },
      "tool_versions" => { "ffmpeg" => tool_version(@ffmpeg, "-version"), "rsvg_convert" => tool_version(@rsvg_convert, "--version") },
      "outputs" => outputs,
      "created_at" => @clock.call.utc.iso8601
    }
  end

  def write_private(path, content)
    FileUtils.mkdir_p(File.dirname(path), mode: 0o700)
    Tempfile.create(["episode-render", ".tmp"], File.dirname(path)) do |temporary|
      temporary.chmod(0o600)
      temporary.binmode
      temporary.write(content)
      temporary.flush
      temporary.fsync
      File.rename(temporary.path, path)
    end
    File.chmod(0o600, path)
  end

  def held(*error_codes)
    result("held", nil, nil, error_codes.flatten.uniq.sort)
  end

  def result(status, bundle_id = nil, bundle_sha256 = nil, error_codes = [])
    Result.new(status: status, bundle_id: bundle_id, bundle_sha256: bundle_sha256, error_codes: error_codes.freeze)
  end
end
