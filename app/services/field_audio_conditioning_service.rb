# frozen_string_literal: true

require "fileutils"
require "open3"

# Lossless-video (-c:v copy) FFmpeg audio conditioning on a derived upload copy.
# Original source files and content-identity hashes remain untouched.
class FieldAudioConditioningService
  Result = Data.define(:path, :applied, :preset, :reason)

  # ponytail: target allowlist and presets are inlined constants rather than
  # per-target YAML schema entries because only field-note series need default
  # smoothing while forensic EMI clips route to dehum; upgrade trigger: when
  # multiple series require distinct per-target DSP profiles in media_intake_targets.yml.
  PRESETS = {
    "outdoor_speech" => "highpass=f=120,highpass=f=120,afftdn=nf=-25:tn=1,adeclick=t=1.5:w=55,acompressor=threshold=-22dB:ratio=2.5:attack=15:release=150:makeup=2,loudnorm=I=-16:TP=-1.5:LRA=11",
    "broadcast_level" => "highpass=f=85,adeclick=t=1.5:w=55,dynaudnorm=f=150:g=15:p=0.9:m=6,loudnorm=I=-14:TP=-1.5:LRA=9",
    "gentle_smooth" => "highpass=f=80,adeclick=t=2:w=55,acompressor=threshold=-20dB:ratio=3:attack=10:release=120:makeup=2,loudnorm=I=-14:TP=-1.5:LRA=11"
  }.freeze

  DEFAULT_PRESET = "broadcast_level"
  DEFAULT_TARGETS = %w[ramblin-amblin].freeze
  TARGET_DEFAULT_PRESETS = {
    "ramblin-amblin" => "outdoor_speech"
  }.freeze

  def self.prepare_upload_copy(asset:, target:, working_file:, audio_bypassed: false, ffmpeg_bin: nil)
    new(ffmpeg_bin: ffmpeg_bin).prepare_upload_copy(
      asset: asset,
      target: target,
      working_file: working_file,
      audio_bypassed: audio_bypassed
    )
  end

  def initialize(ffmpeg_bin: nil)
    @ffmpeg_bin = ffmpeg_bin || resolve_ffmpeg_binary
  end

  def prepare_upload_copy(asset:, target:, working_file:, audio_bypassed: false)
    preset = active_preset(target: target)
    return skipped(working_file, preset, "disabled") unless enabled?
    return skipped(working_file, preset, "target_not_opted_in") unless eligible_target?(target)
    return skipped(working_file, preset, "audio_bypassed") if audio_bypassed
    return skipped(working_file, preset, "resuming_upload_session") if asset.youtube_upload_session_url.present?
    return skipped(working_file, preset, "source_missing") unless working_file.present? && File.file?(working_file)
    return skipped(working_file, preset, "ffmpeg_unavailable") unless @ffmpeg_bin

    filter_graph = PRESETS.fetch(preset)
    derived_path = derived_output_path(working_file)
    FileUtils.rm_f(derived_path)

    command = [
      @ffmpeg_bin,
      "-hide_banner", "-loglevel", "error", "-y",
      "-i", working_file,
      "-map", "0:v?", "-map", "0:a:0",
      "-c:v", "copy",
      "-af", filter_graph,
      "-c:a", "aac", "-b:a", "192k",
      "-movflags", "+faststart",
      derived_path
    ]

    _out, err, status = Open3.capture3(*command)
    if status.success? && File.file?(derived_path) && File.size(derived_path).positive?
      Result.new(path: derived_path, applied: true, preset: preset, reason: "conditioned")
    else
      FileUtils.rm_f(derived_path)
      first_line = err.to_s.lines.first.to_s.strip
      Rails.logger.warn("FieldAudioConditioningService: FFmpeg failed for asset ##{asset.id} (#{first_line[0, 160]}), falling back to raw upload copy.")
      skipped(working_file, preset, "ffmpeg_failed")
    end
  rescue StandardError => e
    FileUtils.rm_f(derived_path) if defined?(derived_path) && derived_path
    Rails.logger.warn("FieldAudioConditioningService: error for asset ##{asset.id} (#{e.class}): #{e.message}")
    skipped(working_file, preset, "ffmpeg_failed")
  end

  private

  def enabled?
    ENV.fetch("AUDIO_CONDITIONING_ENABLED", "true").downcase != "false"
  end

  def active_preset(target: nil)
    default_for_target = TARGET_DEFAULT_PRESETS.fetch(target&.slug.to_s, DEFAULT_PRESET)
    requested = ENV.fetch("AUDIO_CONDITIONING_PRESET", default_for_target).to_s.strip
    PRESETS.key?(requested) ? requested : default_for_target
  end

  def eligible_target?(target)
    return false unless target&.slug

    configured = ENV["AUDIO_CONDITIONING_TARGETS"].to_s.split(",").map(&:strip).reject(&:empty?)
    allowlist = configured.any? ? configured : DEFAULT_TARGETS
    allowlist.include?(target.slug)
  end

  def derived_output_path(working_file)
    ext = File.extname(working_file).presence || ".mp4"
    base = File.basename(working_file, ext)
    File.join(File.dirname(working_file), "#{base}.conditioned#{ext}")
  end

  def resolve_ffmpeg_binary
    bin = PipelineConfigService.ffmpeg_bin
    return nil if bin.blank?

    if bin.include?("/")
      File.file?(bin) && File.executable?(bin) ? bin : nil
    else
      system("which", bin, out: File::NULL, err: File::NULL) ? bin : nil
    end
  end

  def skipped(working_file, preset, reason)
    Result.new(path: working_file, applied: false, preset: preset, reason: reason)
  end
end
