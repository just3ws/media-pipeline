# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "securerandom"
require "yaml"
require_relative "episode_automated_pipeline_release_policy_service"
require_relative "episode_render_bundle_review_service"
require_relative "episode_drive_asset_archive_service"

class EpisodePipelineHandoffService
  PLAYLIST_ID = EpisodeConfig::PLAYLIST_ID
  TARGET_SLUG = "ramblin-aimblin"
  ARTICLE_HOST = "www.just3ws.com"
  MAX_DESCRIPTION_CHARS = 5_000
  Result = Data.define(:status, :filename, :article_url, :error_codes) do
    def staged? = status == "staged_for_media_pipeline"
  end

  def initialize(
    bundle_review: EpisodeRenderBundleReviewService.new,
    package_store: EpisodePackageDraftStore.new,
    asset_archive: EpisodeDriveAssetArchiveService.new
  )
    @bundle_review, @package_store, @asset_archive = bundle_review, package_store, asset_archive
  end

  def stage(bundle_id:, expected_bundle_sha256:, article_slug:)
    return held("invalid_article_slug") unless article_slug.to_s.match?(/\A[a-z0-9]+(?:-[a-z0-9]+)*\z/)
    verified = @bundle_review.verified_bundle(bundle_id: bundle_id, expected_bundle_sha256: expected_bundle_sha256)
    return held("render_bundle_unavailable") unless verified
    return held("automated_media_review_required") unless @bundle_review.cleared?(
      bundle_id: bundle_id, expected_bundle_sha256: expected_bundle_sha256
    )

    manifest = verified.fetch("manifest")
    package_record = @package_store.read(manifest.fetch("episode_id"))
    return held("automated_package_review_required") unless automated_package?(package_record, manifest)
    package = package_record.fetch("package")
    article_url = "https://#{ARTICLE_HOST}/ai/series/ramblin-aimblin/#{article_slug}/"
    metadata_path = output_path(verified.fetch("directory"), manifest, "metadata.json")
    captions_path = output_path(verified.fetch("directory"), manifest, "captions.vtt")
    thumbnail_path = output_path(verified.fetch("directory"), manifest, "thumbnail.jpg")
    video_path = output_path(verified.fetch("directory"), manifest, "episode.mp4")
    return held("render_outputs_unavailable") unless [metadata_path, captions_path, thumbnail_path, video_path].all?

    metadata = JSON.parse(File.read(metadata_path))
    title = metadata.fetch("title")
    return held("episode_metadata_not_private") unless metadata["privacy"] == "private"
    return held("episode_metadata_disclosure_mismatch") unless metadata["ai_disclosure"] == package.dig("release", "ai_disclosure")

    release = {
      "policy_id" => EpisodeAutomatedPipelineReleasePolicyService::POLICY_ID,
      "package_id" => package_record.fetch("package_id"), "package_sha256" => package_record.fetch("package_sha256"),
      "render_bundle_id" => bundle_id, "render_bundle_sha256" => expected_bundle_sha256,
      "media_review_sha256" => Digest::SHA256.file(File.join(verified.fetch("directory"), "review.json")).hexdigest,
      "captions_sha256" => manifest.dig("outputs", "captions.vtt"),
      "article_slug" => article_slug, "article_url" => article_url
    }
    public_sources = package.fetch("sources").map do |source|
      { "url" => source.fetch("canonical_url"), "locator" => source.fetch("locator").fetch("value"),
        "rights" => source.fetch("rights"), "consent" => source.fetch("consent") }
    end
    public_domain_assets = Array(manifest["public_domain_assets"])
    voice_attributions = Array(manifest["voice_attributions"])
    description = build_liner_notes_description(
      package: package, manifest: manifest, article_url: article_url,
      public_sources: public_sources, public_domain_assets: public_domain_assets,
      voice_attributions: voice_attributions
    )
    source_manifest = {
      "schema_version" => "1.0", "episode_id" => package_record.fetch("package_id"),
      "package_sha256" => package_record.fetch("package_sha256"), "render_bundle_sha256" => expected_bundle_sha256,
      "sources" => public_sources,
      "public_domain_assets" => public_domain_assets,
      "voice_attributions" => voice_attributions
    }
    tags = ["Ramblin' & AImblin'", "AI-generated", "just3ws"]
    tags << "Shorts" if manifest["render_format"] == "short"
    sidecar = {
      "title" => title, "description" => description, "privacy" => "private",
      "tags" => tags, "episode_release" => release
    }
    staged = stage_files(
      video_path: video_path, captions_path: captions_path, thumbnail_path: thumbnail_path,
      sidecar: sidecar, source_manifest: source_manifest, article_url: article_url,
      metadata: { "title" => title, "description" => description, "tags" => sidecar.fetch("tags"),
        "privacy" => "private", "ai_disclosure" => package.dig("release", "ai_disclosure") }
    )
    return staged unless staged.staged?

    archived = @asset_archive.archive(
      article_slug: article_slug, article_url: article_url,
      episode_id: package_record.fetch("package_id"),
      package_sha256: package_record.fetch("package_sha256"),
      render_bundle_id: bundle_id, render_bundle_sha256: expected_bundle_sha256,
      public_sources: public_sources, public_domain_assets: public_domain_assets,
      voice_attributions: voice_attributions
    )
    return held(archived.error_code || "drive_asset_archive_failed") unless archived.archived?

    staged
  rescue JSON::ParserError, KeyError, SystemCallError, TypeError
    held("episode_handoff_failed")
  end

  private

  def build_liner_notes_description(package:, manifest:, article_url:, public_sources:, public_domain_assets:, voice_attributions:)
    sections = [
      package.dig("release", "ai_disclosure"),
      "Companion article: #{article_url}\nRamblin' & AImblin' playlist: https://www.youtube.com/playlist?list=#{PLAYLIST_ID}"
    ]

    source_lines = public_sources.map do |s|
      locator = s["locator"].to_s.strip
      locator.empty? || locator == s["url"] ? "- #{s["url"]}" : "- #{s["url"]} (#{locator})"
    end
    sections << (["ARCHIVE SOURCES:"] + source_lines).join("\n") if source_lines.any?

    if public_domain_assets.any?
      pd_lines = public_domain_assets.map do |asset|
        parts = [
          asset["title"].presence || asset["asset_id"],
          asset["creator"].presence,
          asset["license"].presence,
          asset["source_url"].presence
        ].compact
        "- #{parts.join(" | ")}"
      end
      sections << (["PUBLIC DOMAIN / CC0 SAMPLES:"] + pd_lines).join("\n")
    end

    if voice_attributions.any?
      voice_lines = voice_attributions.map { |v| "- #{v}" }
      sections << (["VOICES ON THIS TRACK:"] + voice_lines).join("\n")
    end

    provenance = [
      "Episode: #{package["episode_id"]}",
      "Format: #{manifest["render_format"]}",
      "Bundle: #{manifest["bundle_id"]}"
    ]
    seed = package.dig("provenance", "draw_seed")
    provenance << "AI 8-Ball Seed: #{seed}" if seed.present?
    sections << "LINER NOTES PROVENANCE:\n#{provenance.join(" | ")}"
    sections << "#Shorts #RamblinAndAImblin" if manifest["render_format"] == "short"

    raw = sections.compact.join("\n\n").tr("<>", "()")
    raw.length > MAX_DESCRIPTION_CHARS ? "#{raw[0, MAX_DESCRIPTION_CHARS - 3]}..." : raw
  end

  def automated_package?(record, manifest)
    record && record["status"] == "approved_for_render" &&
      record["package_sha256"] == manifest["package_sha256"] &&
      record.dig("review", "reviewer_kind") == "automated" &&
      record.dig("review", "policy_id") == "ramblin-aimblin-package-release-v1" &&
      record.dig("package", "series", "slug") == TARGET_SLUG &&
      record.dig("package", "series", "playlist_id") == PLAYLIST_ID
  end

  def output_path(directory, manifest, name)
    expected = manifest.fetch("outputs")[name]
    return unless expected.is_a?(String) && expected.match?(/\A[a-f0-9]{64}\z/)

    path = File.join(directory, name)
    return unless File.file?(path) && !File.symlink?(path) && Digest::SHA256.file(path).hexdigest == expected

    path
  end

  def stage_files(video_path:, captions_path:, thumbnail_path:, sidecar:, source_manifest:, article_url:, metadata:)
    target = MediaTarget.find_by!(slug: TARGET_SLUG)
    raise "playlist_mismatch" unless target.playlist_id == PLAYLIST_ID
    base = PipelineConfigService.cloud_base
    raise "drive_root_unavailable" unless base && File.directory?(base)
    pending = File.join(base, TARGET_SLUG, "pending")
    raise "pending_directory_symlink" if File.symlink?(pending)
    FileUtils.mkdir_p(pending, mode: 0o700)

    package_slug = sidecar.dig("episode_release", "article_slug")
    stem = package_slug
    mapping = {
      "#{stem}.mp4" => { source: video_path },
      "#{stem}.vtt" => { source: captions_path },
      "#{stem}.jpg" => { source: thumbnail_path },
      "#{stem}.metadata.json" => { content: JSON.pretty_generate(metadata) + "\n" },
      "#{stem}.yml" => { content: YAML.dump(sidecar) },
      "#{stem}.manifest.json" => { content: JSON.pretty_generate(source_manifest) + "\n" }
    }
    mapping.each do |name, payload|
      destination = File.join(pending, name)
      expected = payload[:source] ? Digest::SHA256.file(payload.fetch(:source)).hexdigest : Digest::SHA256.hexdigest(payload.fetch(:content))
      if File.exist?(destination) || File.symlink?(destination)
        return held("handoff_destination_conflict") unless File.file?(destination) && !File.symlink?(destination) &&
          Digest::SHA256.file(destination).hexdigest == expected
      end
    end
    copied = []
    temporary_paths = []
    mapping.each do |name, payload|
      destination = File.join(pending, name)
      next if File.file?(destination)

      temporary = File.join(pending, ".#{name}.#{SecureRandom.hex(6)}.tmp")
      temporary_paths << temporary
      payload[:source] ? FileUtils.cp(payload.fetch(:source), temporary) : File.binwrite(temporary, payload.fetch(:content))
      File.chmod(0o600, temporary)
      File.rename(temporary, destination)
      copied << destination
    end
    Result.new("staged_for_media_pipeline", "#{stem}.mp4", article_url, [].freeze)
  rescue StandardError
    copied&.each { |path| FileUtils.rm_f(path) }
    held("handoff_stage_failed")
  ensure
    temporary_paths&.each { |path| FileUtils.rm_f(path) }
  end

  def held(code)
    Result.new("held", nil, nil, [code].freeze)
  end
end
