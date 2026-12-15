# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "json_schemer"
require "open3"
require "tempfile"
require "tmpdir"
require "yaml"
require_relative "episode_artifact_screen_service"
require_relative "episode_config"
require_relative "episode_package_draft_store"
require_relative "pipeline_config_service"

class EpisodeNarrationBundleService
  INPUT_ROOT = EpisodeConfig.storage_path(:render_inputs)
  PRONUNCIATIONS_PATH = File.expand_path("../../config/episode_pronunciations.yml", __dir__)
  ESPEAK_NG = "/opt/homebrew/opt/espeak-ng/bin/espeak-ng"
  MACOS_SAY = "/usr/bin/say"
  UVX_BIN = "/opt/homebrew/bin/uvx"
  COORDINATED_COPY_HELPER = File.expand_path("../../bin/media_pipeline_coordinated_copy.swift", __dir__)
  MIKE_VOICE_ID = EpisodeConfig::MIKE_VOICE_ID
  MIKE_VOICE_MODEL = EpisodeConfig::MIKE_VOICE_MODEL
  FFMPEG = PipelineConfigService.ffmpeg_bin
  FFPROBE = PipelineConfigService.ffprobe_bin
  ALLOWED_VOICES = EpisodeConfig::ALLOWED_VOICES
  PLAN_SCHEMA_PATH = EpisodeConfig.schema_path("episode-narration-plan.v1.schema.json")
  MAX_PLAN_BYTES = 100_000
  Result = Data.define(:status, :package_id, :package_sha256, :beats, :error_codes) do
    def ready? = status == "narration_ready"
  end

  def self.mike_ref_wav
    configured = PipelineConfigService.env_val("EPISODE_MIKE_VOICE_REF")
    configured && !configured.empty? ? File.expand_path(configured) : EpisodeConfig::MIKE_VOICE_REF_DEFAULT
  end

  def self.mike_voice_available?
    File.executable?(UVX_BIN) && File.file?(mike_ref_wav)
  end

  def initialize(
    package_store: EpisodePackageDraftStore.new, input_root: INPUT_ROOT,
    espeak_ng: ESPEAK_NG, macos_say: MACOS_SAY, ffmpeg: FFMPEG, ffprobe: FFPROBE,
    uvx_bin: UVX_BIN, mike_ref_wav: self.class.mike_ref_wav,
    command_runner: ->(*command, **options) { Open3.capture3(*command, **options) },
    artifact_screen: EpisodeArtifactScreenService.method(:screen)
  )
    @package_store = package_store
    @input_root = File.expand_path(input_root)
    @espeak_ng, @macos_say, @ffmpeg, @ffprobe = espeak_ng, macos_say, ffmpeg, ffprobe
    @uvx_bin, @mike_ref_wav = uvx_bin, mike_ref_wav
    @command_runner, @artifact_screen = command_runner, artifact_screen
  end

  def narrate(plan, scanner_path: PipelineConfigService.public_surface_scanner_path)
    return held("invalid_narration_plan") unless valid_plan?(plan)

    record = @package_store.read(plan.fetch("package_id"))
    return held("package_unavailable", package_id: plan["package_id"]) unless record
    return held("package_not_approved_for_render", package_id: plan["package_id"]) unless record["status"] == "approved_for_render"
    return held("stale_package_hash", package_id: plan["package_id"]) unless record["package_sha256"] == plan["package_sha256"]

    package = record.fetch("package")
    return held("narration_not_disclosed", package_id: plan["package_id"]) unless package.dig("release", "ai_disclosure").to_s.match?(/synthetic (?:narrat(?:or|ion)|model of Mike Hall's voice)|AI[- ](?:generated|assembled) narration/i)
    return held("narration_beat_mismatch", package_id: plan["package_id"]) unless matching_beats?(package, plan)
    return held("narration_text_not_in_script", package_id: plan["package_id"]) unless text_bound_to_script?(package, plan)

    output_dir = prepare_output_dir(plan.fetch("package_id"))
    return held("narration_output_unavailable", package_id: plan["package_id"]) unless output_dir
    existing = load_existing_outputs(plan, output_dir)
    return existing if existing

    filenames = plan.fetch("beats").flat_map do |beat|
      ["#{beat.fetch("beat_id")}.wav", "#{beat.fetch("beat_id")}.vtt"]
    end
    return held("narration_output_exists", package_id: plan["package_id"]) if filenames.any? do |name|
      path = File.join(output_dir, name)
      File.exist?(path) || File.symlink?(path)
    end

    work_dir = Dir.mktmpdir("episode-voice-", output_dir)
    File.chmod(0o700, work_dir)
    outputs = plan.fetch("beats").map.with_index do |beat, index|
      render_beat(beat, index, plan, work_dir, output_dir, scanner_path)
    end
    failure = outputs.find { |output| output.is_a?(Array) }
    if failure
      outputs.grep(Hash).each do |output|
        FileUtils.rm_f(output["audio_path"])
        FileUtils.rm_f(output["captions_path"])
      end
      return held(*failure, package_id: plan["package_id"])
    end

    current = @package_store.read(plan.fetch("package_id"))
    unless current && current["status"] == "approved_for_render" && current["package_sha256"] == plan["package_sha256"]
      outputs.each do |output|
        FileUtils.rm_f(output["audio_path"])
        FileUtils.rm_f(output["captions_path"])
      end
      return held("package_review_changed_during_narration", package_id: plan["package_id"])
    end

    unless write_manifest(plan, outputs, output_dir)
      outputs.each do |output|
        FileUtils.rm_f(output["audio_path"])
        FileUtils.rm_f(output["captions_path"])
      end
      return held("narration_manifest_write_failed", package_id: plan["package_id"])
    end

    Result.new("narration_ready", plan["package_id"], plan["package_sha256"], outputs.freeze, [].freeze)
  rescue StandardError
    held("narration_generation_failed", package_id: plan.is_a?(Hash) ? plan["package_id"] : nil)
  ensure
    FileUtils.rm_rf(work_dir) if work_dir && File.directory?(work_dir)
  end

  private

  def valid_plan?(plan)
    plan.is_a?(Hash) && JSON.generate(plan).bytesize <= MAX_PLAN_BYTES && plan_schema.validate(plan).none? &&
      plan.keys.sort == %w[beats package_id package_sha256 pitch schema_version speed_wpm voice].sort &&
      ALLOWED_VOICES.include?(plan["voice"])
  rescue JSON::GeneratorError, JSON::ParserError, SystemCallError
    false
  end

  def plan_schema
    @plan_schema ||= JSONSchemer.schema(JSON.parse(File.read(PLAN_SCHEMA_PATH)))
  end

  def matching_beats?(package, plan)
    package.fetch("storyboard").map { |beat| [beat.fetch("beat_id"), beat.fetch("asset_source_id")] } ==
      plan.fetch("beats").map { |beat| [beat.fetch("beat_id"), beat.fetch("source_id")] }
  end

  def text_bound_to_script?(package, plan)
    script = package.fetch("artifacts").find { |artifact| artifact["kind"] == "episode_script" }&.fetch("content")
    return false unless script.is_a?(String)

    normalized_script = normalize(script)
    plan.fetch("beats").all? do |beat|
      beat.fetch("lines").all? { |line| normalized_script.include?(normalize(line)) }
    end
  end

  def render_beat(beat, index, plan, work_dir, output_dir, scanner_path)
    completed = false
    pieces = []
    durations = []
    beat_voice = beat["voice"] || plan.fetch("voice")
    beat.fetch("lines").each_with_index do |line, line_index|
      screened = @artifact_screen.call(line, scanner_path: scanner_path)
      return ["narration_screen_required"] unless screened.status == "no_patterns_detected"

      text_path = File.join(work_dir, format("line-%03d-%03d.txt", index, line_index))
      wav_path = File.join(work_dir, format("line-%03d-%03d.wav", index, line_index))
      write_private(text_path, spoken_text(line) + "\n")
      return ["narration_voice_generation_failed"] unless synthesize_line(plan, beat_voice, text_path, wav_path, work_dir, index, line_index)

      duration = probe_duration(wav_path)
      return ["narration_duration_unavailable"] unless duration&.positive?

      pieces << [wav_path, line]
      durations << duration
    end

    audio_tmp = File.join(work_dir, "beat-#{index}.wav")
    concat = File.join(work_dir, "beat-#{index}.ffconcat")
    write_private(concat, ["ffconcat version 1.0", *pieces.map { |path, _| "file '#{File.basename(path)}'" }].join("\n") + "\n")
    concat_command = [
      @ffmpeg, "-hide_banner", "-loglevel", "error", "-y", "-f", "concat", "-safe", "1",
      "-i", concat
    ]
    concat_command.concat(["-af", "loudnorm=I=-14:TP=-1.5:LRA=11"]) if beat_voice.start_with?("macos:", "mike:")
    concat_command.concat(["-c:a", "pcm_s16le", "-ar", "48000", "-ac", "2", audio_tmp])
    _stdout, _stderr, status = @command_runner.call(*concat_command)
    return ["narration_audio_concat_failed"] unless status.success? && File.file?(audio_tmp) && File.size(audio_tmp).positive?

    actual_duration = probe_duration(audio_tmp)
    return ["narration_duration_mismatch"] unless actual_duration && (actual_duration - durations.sum).abs <= 0.2

    audio_name = "#{beat.fetch("beat_id")}.wav"
    caption_name = "#{beat.fetch("beat_id")}.vtt"
    audio_path = File.join(output_dir, audio_name)
    captions_path = File.join(output_dir, caption_name)
    return ["narration_output_exists"] if [audio_path, captions_path].any? { |path| File.exist?(path) || File.symlink?(path) }

    FileUtils.copy_file(audio_tmp, audio_path)
    File.chmod(0o600, audio_path)
    vtt = captions_vtt(pieces, durations)
    write_private(captions_path, vtt)
    completed = true
    {
      "beat_id" => beat.fetch("beat_id"), "source_id" => beat.fetch("source_id"),
      "audio_path" => audio_path, "audio_sha256" => Digest::SHA256.file(audio_path).hexdigest,
      "captions_path" => captions_path, "captions_sha256" => Digest::SHA256.file(captions_path).hexdigest,
      "duration_seconds" => actual_duration
    }
  rescue SystemCallError
    ["narration_output_write_failed"]
  ensure
    unless completed
      FileUtils.rm_f(audio_path) if audio_path
      FileUtils.rm_f(captions_path) if captions_path
    end
  end

  def synthesize_line(plan, voice, text_path, wav_path, work_dir, index, line_index)
    if voice == MIKE_VOICE_ID
      return true if synthesize_mike_line(text_path, wav_path, work_dir, index, line_index)
      return false unless File.executable?(@macos_say)

      log_tts_failure(voice, index, line_index, "falling back to macos:Daniel (English (UK))")
      voice = "macos:Daniel (English (UK))"
    end

    if voice.start_with?("macos:")
      voice_name = voice.delete_prefix("macos:")
      aiff_path = File.join(work_dir, format("line-%03d-%03d.aiff", index, line_index))
      _stdout, say_stderr, say_status = @command_runner.call(
        @macos_say, "-v", voice_name, "-r", plan.fetch("speed_wpm").to_s, "-f", text_path, "-o", aiff_path
      )
      unless say_status.success? && File.file?(aiff_path) && File.size(aiff_path).positive?
        log_tts_failure(voice, index, line_index, "say failed: #{stderr_tail(say_stderr)}")
        return false
      end

      _stdout, ffmpeg_stderr, ffmpeg_status = @command_runner.call(
        @ffmpeg, "-hide_banner", "-loglevel", "error", "-y", "-i", aiff_path,
        "-c:a", "pcm_s16le", "-ar", "48000", "-ac", "2", wav_path
      )
      ok = ffmpeg_status.success? && File.file?(wav_path) && File.size(wav_path).positive?
      log_tts_failure(voice, index, line_index, "ffmpeg transcode failed: #{stderr_tail(ffmpeg_stderr)}") unless ok
      return ok
    end

    command = [
      @espeak_ng, "-v", voice, "-s", plan.fetch("speed_wpm").to_s,
      "-p", plan.fetch("pitch").to_s, "-a", "170", "-f", text_path, "-w", wav_path
    ]
    _stdout, espeak_stderr, status = @command_runner.call(*command)
    ok = status.success? && File.file?(wav_path) && File.size(wav_path).positive?
    log_tts_failure(voice, index, line_index, "espeak-ng failed: #{stderr_tail(espeak_stderr)}") unless ok
    ok
  end

  def synthesize_mike_line(text_path, wav_path, work_dir, index, line_index)
    ref_wav = stage_mike_ref_wav(work_dir, index, line_index)
    return false unless ref_wav

    prefix = format("line-%03d-%03d-mike", index, line_index)
    text = File.read(text_path, encoding: "UTF-8").strip
    _stdout, stderr, tts_status = @command_runner.call(
      @uvx_bin, "--from", "mlx-audio", "mlx_audio.tts.generate",
      "--model", MIKE_VOICE_MODEL,
      "--ref_audio", ref_wav,
      "--text", text,
      "--output_path", work_dir,
      "--file_prefix", prefix
    )
    generated = Dir.glob(File.join(work_dir, "#{prefix}*.wav")).sort.first
    unless tts_status.success? && generated && File.file?(generated) && File.size(generated).positive?
      log_tts_failure(MIKE_VOICE_ID, index, line_index, "mlx-audio failed (exit=#{tts_status.respond_to?(:exitstatus) ? tts_status.exitstatus : 'unknown'}): #{stderr_tail(stderr)}")
      return false
    end

    _stdout, ffmpeg_stderr, ffmpeg_status = @command_runner.call(
      @ffmpeg, "-hide_banner", "-loglevel", "error", "-y", "-i", generated,
      "-c:a", "pcm_s16le", "-ar", "48000", "-ac", "2", wav_path
    )
    ok = ffmpeg_status.success? && File.file?(wav_path) && File.size(wav_path).positive?
    log_tts_failure(MIKE_VOICE_ID, index, line_index, "ffmpeg transcode failed: #{stderr_tail(ffmpeg_stderr)}") unless ok
    ok
  end

  def stage_mike_ref_wav(work_dir, index, line_index)
    unless File.file?(@mike_ref_wav)
      log_tts_failure(MIKE_VOICE_ID, index, line_index, "ref_audio missing: #{@mike_ref_wav}")
      return nil
    end

    return @mike_ref_wav unless cloud_backed_path?(@mike_ref_wav) || dataless_file?(@mike_ref_wav)

    staged_ref = File.join(work_dir, "mike-ref.wav")
    return staged_ref if File.file?(staged_ref) && File.size(staged_ref).positive?

    target_size = (File.size(@mike_ref_wav) rescue nil)
    unless target_size&.positive? && File.file?(COORDINATED_COPY_HELPER)
      log_tts_failure(MIKE_VOICE_ID, index, line_index, "coordinated ref_audio staging unavailable: #{@mike_ref_wav}")
      return nil
    end

    _stdout, stderr, status = @command_runner.call(
      "/usr/bin/swift", COORDINATED_COPY_HELPER, @mike_ref_wav, staged_ref, target_size.to_s
    )
    unless status.success? && File.file?(staged_ref) && File.size(staged_ref) == target_size
      log_tts_failure(MIKE_VOICE_ID, index, line_index, "coordinated ref_audio copy failed: #{stderr_tail(stderr)}")
      return nil
    end

    staged_ref
  end

  def cloud_backed_path?(path)
    resolved = File.realpath(path) rescue File.expand_path(path.to_s)
    resolved.include?("/CloudStorage/")
  end

  def dataless_file?(path)
    (File.stat(path).blocks rescue 0).zero?
  end

  def stderr_tail(stderr)
    text = stderr.to_s.strip
    text.length > 400 ? text[-400..] : text
  end

  def log_tts_failure(voice, index, line_index, detail)
    return unless defined?(Rails) && Rails.logger

    Rails.logger.error("EpisodeNarrationBundleService: TTS synthesis failed (voice=#{voice}, beat=#{index}, line=#{line_index}): #{detail}")
  end

  def spoken_text(line)
    text = line.to_s.sub(/\A(?:Archivist|Skeptic|Mike|Zoe):\s*/i, "").dup
    pronunciations.each do |term, spoken|
      pattern = /\b#{Regexp.escape(term)}\b/i
      text.gsub!(pattern, spoken)
    end
    text
  end

  def pronunciations
    @pronunciations ||= if File.file?(PRONUNCIATIONS_PATH)
      loaded = YAML.safe_load_file(PRONUNCIATIONS_PATH)
      loaded.is_a?(Hash) && loaded["pronunciations"].is_a?(Hash) ? loaded["pronunciations"] : {}
    else
      {}
    end
  rescue Psych::SyntaxError, SystemCallError
    {}
  end

  def captions_vtt(pieces, durations)
    cues = []
    offset = 0.0
    pieces.each_with_index do |(_path, text), index|
      duration = durations.fetch(index)
      cues << [offset, offset + duration, text]
      offset += duration
    end
    rows = ["WEBVTT", ""]
    cues.each_with_index do |(start, finish, text), index|
      rows.concat([index + 1, "#{format_vtt_time(start)} --> #{format_vtt_time(finish)}", text, ""])
    end
    rows.join("\n")
  end

  def probe_duration(path)
    stdout, _stderr, status = @command_runner.call(
      @ffprobe, "-v", "error", "-show_entries", "format=duration",
      "-of", "default=noprint_wrappers=1:nokey=1", path
    )
    return unless status.success?

    duration = Float(stdout.strip)
    duration if duration.finite? && duration.positive?
  rescue ArgumentError
    nil
  end

  def format_vtt_time(value)
    millis = (value * 1000).round
    hours, millis = millis.divmod(3_600_000)
    minutes, millis = millis.divmod(60_000)
    seconds, millis = millis.divmod(1000)
    format("%02d:%02d:%02d.%03d", hours, minutes, seconds, millis)
  end

  def normalize(text)
    text.unicode_normalize(:nfc).gsub(/\s+/, " ").strip
  end

  def prepare_output_dir(package_id)
    FileUtils.mkdir_p(@input_root, mode: 0o700)
    raise "input_root_symlink" if File.symlink?(@input_root)
    File.chmod(0o700, @input_root)
    package_dir = File.join(@input_root, package_id)
    return nil if File.symlink?(package_dir)

    FileUtils.mkdir_p(package_dir, mode: 0o700)
    File.chmod(0o700, package_dir)
    narration_dir = File.join(package_dir, "narration")
    return nil if File.symlink?(narration_dir)

    FileUtils.mkdir_p(narration_dir, mode: 0o700)
    File.chmod(0o700, narration_dir)
    narration_dir
  end

  def load_existing_outputs(plan, output_dir)
    manifest_path = File.join(output_dir, "narration-manifest.json")
    return if !File.exist?(manifest_path) && !File.symlink?(manifest_path)
    return held("narration_manifest_invalid", package_id: plan["package_id"]) unless File.file?(manifest_path) && !File.symlink?(manifest_path)

    manifest = JSON.parse(File.binread(manifest_path))
    plan_sha256 = Digest::SHA256.hexdigest(JSON.generate(plan))
    return held("narration_manifest_mismatch", package_id: plan["package_id"]) unless manifest.is_a?(Hash) &&
      (manifest.keys - %w[beats package_id package_sha256 plan_sha256 schema_version voice voices]).empty? &&
      %w[beats package_id package_sha256 plan_sha256 schema_version].all? { |k| manifest.key?(k) } &&
      manifest["schema_version"] == "1.0" && manifest["package_id"] == plan["package_id"] &&
      manifest["package_sha256"] == plan["package_sha256"] && manifest["plan_sha256"] == plan_sha256

    saved_beats = manifest["beats"]
    expected_beats = plan.fetch("beats")
    return held("narration_manifest_mismatch", package_id: plan["package_id"]) unless saved_beats.is_a?(Array) &&
      saved_beats.map { |beat| beat["beat_id"] } == expected_beats.map { |beat| beat.fetch("beat_id") }

    outputs = expected_beats.zip(saved_beats).map do |beat, saved|
      audio_path = File.join(output_dir, "#{beat.fetch("beat_id")}.wav")
      captions_path = File.join(output_dir, "#{beat.fetch("beat_id")}.vtt")
      next unless private_output?(audio_path, saved["audio_sha256"]) &&
        private_output?(captions_path, saved["captions_sha256"]) &&
        captions_match_lines?(captions_path, beat.fetch("lines"))

      duration = probe_duration(audio_path)
      next unless duration && (duration - Float(saved.fetch("duration_seconds"))).abs <= 0.2

      {
        "beat_id" => beat.fetch("beat_id"), "source_id" => beat.fetch("source_id"),
        "audio_path" => audio_path, "audio_sha256" => saved.fetch("audio_sha256"),
        "captions_path" => captions_path, "captions_sha256" => saved.fetch("captions_sha256"),
        "duration_seconds" => duration
      }
    end
    return held("narration_manifest_outputs_invalid", package_id: plan["package_id"]) if outputs.any?(&:nil?)

    Result.new("narration_ready", plan["package_id"], plan["package_sha256"], outputs.freeze, [].freeze)
  rescue JSON::ParserError, KeyError, SystemCallError, TypeError, ArgumentError
    held("narration_manifest_invalid", package_id: plan["package_id"])
  end

  def private_output?(path, expected_sha256)
    return false unless expected_sha256.is_a?(String) && expected_sha256.match?(/\A[a-f0-9]{64}\z/)
    return false unless File.file?(path) && !File.symlink?(path) && (File.stat(path).mode & 0o077).zero?

    Digest::SHA256.file(path).hexdigest == expected_sha256
  rescue SystemCallError
    false
  end

  def captions_match_lines?(path, expected_lines)
    vtt = File.binread(path).force_encoding(Encoding::UTF_8)
    return false unless vtt.valid_encoding? && vtt.start_with?("WEBVTT")

    cues = vtt.gsub("\r\n", "\n").split(/\n\s*\n/).drop(1).map do |block|
      lines = block.lines.map(&:strip).reject(&:empty?)
      text_index = lines.index { |line| line.include?(" --> ") }
      text_index && lines.drop(text_index + 1).join(" ")
    end
    cues == expected_lines
  rescue SystemCallError
    false
  end

  def write_manifest(plan, outputs, output_dir)
    used_voices = plan.fetch("beats").map { |beat| beat["voice"] || plan.fetch("voice") }.uniq
    manifest = {
      "schema_version" => "1.0", "package_id" => plan.fetch("package_id"),
      "package_sha256" => plan.fetch("package_sha256"),
      "plan_sha256" => Digest::SHA256.hexdigest(JSON.generate(plan)),
      "voice" => plan.fetch("voice"),
      "voices" => used_voices,
      "beats" => outputs.map do |output|
        { "beat_id" => output.fetch("beat_id"), "audio_sha256" => output.fetch("audio_sha256"),
          "captions_sha256" => output.fetch("captions_sha256"), "duration_seconds" => output.fetch("duration_seconds") }
      end
    }
    path = File.join(output_dir, "narration-manifest.json")
    return false if File.exist?(path) || File.symlink?(path)

    Tempfile.create([".narration-manifest-", ".tmp"], output_dir) do |temporary|
      temporary.chmod(0o600)
      temporary.write(JSON.generate(manifest) + "\n")
      temporary.flush
      temporary.fsync
      File.rename(temporary.path, path)
      File.chmod(0o600, path)
    end
    true
  rescue SystemCallError, JSON::GeneratorError
    false
  end

  def write_private(path, content)
    Tempfile.create(["episode-narration-", ".tmp"], File.dirname(path)) do |temporary|
      temporary.chmod(0o600)
      temporary.write(content)
      temporary.flush
      temporary.fsync
      File.rename(temporary.path, path)
    end
    File.chmod(0o600, path)
  end

  def held(code, package_id: nil)
    Result.new("held", package_id, nil, [].freeze, [code].freeze)
  end
end
