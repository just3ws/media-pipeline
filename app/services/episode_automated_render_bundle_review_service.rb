# frozen_string_literal: true

require "digest"
require "json"
require "open3"
require_relative "episode_automated_artifact_review_service"
require_relative "pipeline_config_service"
require_relative "episode_package_contract"
require_relative "episode_package_draft_store"
require_relative "episode_render_bundle_review_service"

class EpisodeAutomatedRenderBundleReviewService
  POLICY_ID = EpisodeRenderBundleReviewService::AUTOMATED_POLICY_ID
  FFMPEG_PROBE = EpisodeRenderBundleService::FFPROBE
  FFMPEG = EpisodeRenderBundleService::FFMPEG
  MIN_INTEGRATED_LUFS = -45.0
  MAX_INTEGRATED_LUFS = -6.0
  MAX_BLACK_RATIO = 0.85
  MAX_CAPTION_BYTES = 2_000_000

  Result = Data.define(:status, :bundle_id, :review_sha256, :evidence_sha256, :error_codes) do
    def clear? = status == "automated_media_review_clear"
  end

  def initialize(
    package_store: EpisodePackageDraftStore.new,
    bundle_review: EpisodeRenderBundleReviewService.new,
    artifact_review: EpisodeAutomatedArtifactReviewService.new,
    ffprobe: FFMPEG_PROBE,
    ffmpeg: FFMPEG,
    command_runner: ->(*command) { Open3.capture3(*command, binmode: true) }
  )
    @package_store, @bundle_review, @artifact_review = package_store, bundle_review, artifact_review
    @ffprobe, @ffmpeg, @command_runner = ffprobe, ffmpeg, command_runner
  end

  def review(bundle_id:, expected_bundle_sha256:, scanner_path: PipelineConfigService.public_surface_scanner_path)
    verified = @bundle_review.verified_bundle(bundle_id: bundle_id, expected_bundle_sha256: expected_bundle_sha256)
    return held(bundle_id, "bundle_unavailable") unless verified

    directory = verified.fetch("directory")
    manifest = verified.fetch("manifest")
    package_record = @package_store.read(manifest.fetch("episode_id"))
    return held(bundle_id, "automated_package_policy_required") unless automated_package?(package_record)
    package = package_record.fetch("package")
    validation = EpisodePackageContract.validate(
      package, release_ready: true, source_catalog: EpisodeSourceCatalogStore.new.read, automated_release: true
    )
    return held(bundle_id, *validation.error_codes) unless validation.valid?
    return held(bundle_id, "automated_media_scope_unsupported") unless supported_media_scope?(package)

    captions_path = output_path(directory, manifest, "captions.vtt")
    metadata_path = output_path(directory, manifest, "metadata.json")
    video_path = output_path(directory, manifest, "episode.mp4")
    thumbnail_path = output_path(directory, manifest, "thumbnail.jpg")
    return held(bundle_id, "automated_media_output_missing") unless [captions_path, metadata_path, video_path, thumbnail_path].all?

    captions = File.binread(captions_path)
    metadata_text = File.binread(metadata_path)
    return held(bundle_id, "automated_caption_invalid") unless valid_captions?(captions, package)
    metadata = JSON.parse(metadata_text)
    return held(bundle_id, "automated_metadata_invalid") unless valid_metadata?(metadata, package)
    media = probe_video(video_path)
    render_format = manifest.fetch("render_format")
    return held(bundle_id, "automated_media_technical_check_failed") unless valid_media_metadata?(media, format: render_format)
    loudness = probe_audio_loudness(video_path)
    return held(bundle_id, "automated_media_audio_loudness_failed") unless valid_audio_loudness?(loudness)
    black_ratio = probe_black_frame_ratio(video_path, duration: Float(media.dig("format", "duration")))
    return held(bundle_id, "automated_media_visual_check_failed") unless valid_visual_ratio?(black_ratio)

    contextual_content = [package.fetch("artifacts").find { |item| item["kind"] == "episode_script" }.fetch("content"), captions.force_encoding(Encoding::UTF_8), metadata_text.force_encoding(Encoding::UTF_8)].join("\n\n")
    contextual_hash = Digest::SHA256.hexdigest(contextual_content.b)
    context = @artifact_review.review(
      content: contextual_content, artifact_kind: "episode_script",
      expected_content_sha256: contextual_hash, scanner_path: scanner_path
    )
    return held(bundle_id, *(context.finding_codes.presence || ["automated_media_context_review_failed"])) unless context.clear?

    checks = EpisodeRenderBundleReviewService::CHECKS.to_h { |name| [name, true] }
    evidence = {
      "policy_id" => POLICY_ID, "package_sha256" => package_record.fetch("package_sha256"),
      "output_hashes" => manifest.fetch("outputs"), "contextual_content_sha256" => contextual_hash,
      "contextual_policy_id" => context.policy_id, "contextual_model" => context.model,
      "technical_metadata_sha256" => Digest::SHA256.hexdigest(JSON.generate(media)),
      "audio_integrated_lufs" => loudness.round(2),
      "visual_black_ratio" => black_ratio.round(4),
      "checks" => checks
    }
    evidence_sha256 = Digest::SHA256.hexdigest(JSON.generate(evidence))
    reviewed = @bundle_review.record_automated_review(
      bundle_id: bundle_id, expected_bundle_sha256: expected_bundle_sha256,
      checks: checks, evidence_sha256: evidence_sha256, policy_id: POLICY_ID
    )
    Result.new(reviewed.status, bundle_id, reviewed.review_sha256, evidence_sha256, reviewed.error_codes)
  rescue JSON::ParserError, KeyError, SystemCallError, TypeError
    held(bundle_id, "automated_media_review_failed")
  end

  private

  def automated_package?(record)
    record && record["status"] == "approved_for_render" &&
      record.dig("review", "reviewer_kind") == "automated" &&
      record.dig("review", "policy_id") == "ramblin-aimblin-package-release-v1" &&
      record.dig("package", "series", "slug") == "ramblin-aimblin"
  end

  def supported_media_scope?(package)
    package.fetch("storyboard").all? do |beat|
      beat.fetch("visual_treatment") == "original_graphic" &&
        beat.fetch("voice_treatment") == "synthetic_narration" &&
        beat.fetch("ai_depiction_of_real_person") == false && [true, false].include?(beat.fetch("voice_clone")) &&
        beat.fetch("rights").in?(%w[cleared not_applicable]) && beat.fetch("consent").in?(%w[confirmed not_applicable])
    end
  end

  def output_path(directory, manifest, name)
    hash = manifest.fetch("outputs")[name]
    return unless hash.is_a?(String) && hash.match?(/\A[a-f0-9]{64}\z/)

    path = File.join(directory, name)
    return unless File.file?(path) && !File.symlink?(path) && Digest::SHA256.file(path).hexdigest == hash

    path
  end

  def valid_captions?(captions, package)
    return false unless captions.bytesize.between?(1, MAX_CAPTION_BYTES)
    return false unless captions.dup.force_encoding(Encoding::UTF_8).valid_encoding?

    script = package.fetch("artifacts").find { |item| item["kind"] == "episode_script" }.fetch("content")
    blocks = captions.dup.force_encoding(Encoding::UTF_8).gsub("\r\n", "\n").split(/\n\s*\n/).drop(1)
    return false if blocks.empty?

    blocks.all? do |block|
      lines = block.lines.map(&:strip).reject(&:empty?)
      cue = lines.drop_while { |line| !line.include?(" --> ") }.drop(1).join(" ")
      cue.present? && script.include?(cue)
    end
  end

  def valid_metadata?(metadata, package)
    metadata.is_a?(Hash) && metadata["privacy"] == "private" &&
      metadata["ai_disclosure"] == package.dig("release", "ai_disclosure") &&
      metadata["title"].is_a?(String) && metadata["description"].is_a?(String)
  end

  def probe_video(path)
    stdout, _stderr, status = @command_runner.call(
      @ffprobe, "-v", "error", "-print_format", "json", "-show_format", "-show_streams", path
    )
    return unless status.success?

    JSON.parse(stdout)
  end

  def probe_audio_loudness(path)
    _stdout, stderr, status = @command_runner.call(
      @ffmpeg, "-hide_banner", "-nostats", "-i", path, "-af", "ebur128=framelog=quiet", "-f", "null", "-"
    )
    return unless status.success?

    match = stderr.to_s.dup.force_encoding(Encoding::UTF_8).scrub.scan(/^\s*I:\s*(-?\d+(?:\.\d+)?)\s*LUFS/).last
    return unless match

    Float(match.first)
  rescue ArgumentError, TypeError
    nil
  end

  def valid_audio_loudness?(loudness)
    loudness.is_a?(Float) && loudness.finite? && loudness.between?(MIN_INTEGRATED_LUFS, MAX_INTEGRATED_LUFS)
  end

  def probe_black_frame_ratio(path, duration:)
    return nil unless duration.is_a?(Float) && duration.positive?

    _stdout, stderr, status = @command_runner.call(
      @ffmpeg, "-hide_banner", "-nostats", "-i", path, "-vf", "blackdetect=d=0.5:pix_th=0.10", "-an", "-f", "null", "-"
    )
    return unless status.success?

    black_seconds = stderr.to_s.dup.force_encoding(Encoding::UTF_8).scrub
      .scan(/black_duration:(\d+(?:\.\d+)?)/)
      .sum { |match| Float(match.first) }
    (black_seconds / duration).clamp(0.0, 1.0)
  rescue ArgumentError, TypeError
    nil
  end

  def valid_visual_ratio?(black_ratio)
    black_ratio.is_a?(Float) && black_ratio.finite? && black_ratio <= MAX_BLACK_RATIO
  end

  def valid_media_metadata?(media, format: "anchor")
    return false unless %w[anchor short].include?(format)

    streams = media.fetch("streams")
    return false unless streams.length == 2
    video = streams.find { |stream| stream["codec_type"] == "video" }
    audio = streams.find { |stream| stream["codec_type"] == "audio" }
    return false unless video && audio && video["codec_name"] == "h264" && audio["codec_name"] == "aac"
    dimensions = format == "short" ? [1080, 1920] : [1920, 1080]
    return false unless [video["width"], video["height"]] == dimensions
    forbidden = %w[location location-eng com.apple.quicktime.location.iso6709 creation_time gpscoordinates]
    tags = [media.dig("format", "tags").to_h, *streams.map { |stream| stream.fetch("tags", {}).to_h }]
    return false unless tags.all? { |entry| (entry.keys.map(&:downcase) & forbidden).empty? }

    duration = Float(media.dig("format", "duration"))
    format == "short" ? duration.between?(15, 180) : duration.between?(30, 600)
  rescue ArgumentError, TypeError
    false
  end

  def held(bundle_id, *codes)
    Result.new("held", bundle_id, nil, nil, codes.flatten.uniq.sort.freeze)
  end
end
