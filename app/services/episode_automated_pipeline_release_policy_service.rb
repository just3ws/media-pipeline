# frozen_string_literal: true

require "digest"
require "json"
require "uri"
require_relative "episode_package_contract"
require_relative "episode_package_draft_store"
require_relative "episode_render_bundle_review_service"
require_relative "episode_source_catalog_store"

class EpisodeAutomatedPipelineReleasePolicyService
  POLICY_ID = "ramblin-aimblin-pipeline-release-v1"
  REVIEWER = "Ramblin' & AImblin' automated policy v1"
  PLAYLIST_ID = EpisodeConfig::PLAYLIST_ID
  ARTICLE_HOST = "www.just3ws.com"
  REVIEW = Data.define(:status, :evidence_sha256, :captions, :error_codes) do
    def clear? = status == "automated_episode_release_clear"
  end

  def initialize(
    package_store: EpisodePackageDraftStore.new,
    bundle_review: EpisodeRenderBundleReviewService.new,
    catalog_store: EpisodeSourceCatalogStore.new
  )
    @package_store, @bundle_review, @catalog_store = package_store, bundle_review, catalog_store
  end

  def verify(asset, verify_media: true)
    release = asset.sidecar_data.to_h["episode_release"]
    return held("episode_release_attestation_missing") unless valid_release_record?(release)
    return held("episode_release_wrong_target") unless asset.media_target&.slug == "ramblin-aimblin" &&
      asset.media_target.playlist_id == PLAYLIST_ID

    package_record = @package_store.read(release.fetch("package_id"))
    return held("episode_package_not_approved") unless automated_package?(package_record, release)
    package = package_record.fetch("package")
    contract = EpisodePackageContract.validate(
      package, release_ready: true, source_catalog: @catalog_store.read, automated_release: true
    )
    return held(*contract.error_codes) unless contract.valid?
    return held("episode_article_url_invalid") unless valid_article_url?(release.fetch("article_url"), release.fetch("article_slug"))
    return held("episode_playlist_mismatch") unless package.dig("series", "playlist_id") == PLAYLIST_ID

    bundle_dir = File.join(EpisodeRenderBundleService::OUTPUT_ROOT, release.fetch("render_bundle_id"))
    bundle_record = read_bundle_record(bundle_dir, release)
    return held("episode_render_review_not_clear") unless bundle_record
    return held("episode_bundle_not_current") unless @bundle_review.cleared?(
      bundle_id: release.fetch("render_bundle_id"), expected_bundle_sha256: release.fetch("render_bundle_sha256")
    )

    manifest = bundle_record.fetch("manifest")
    return held("episode_asset_hash_mismatch") if verify_media && !asset_media_matches?(asset, manifest)
    captions_path = File.join(bundle_dir, "captions.vtt")
    captions = File.binread(captions_path)
    return held("episode_caption_hash_mismatch") unless Digest::SHA256.hexdigest(captions) == release.fetch("captions_sha256")
    return held("episode_caption_script_mismatch") unless captions_match_script?(captions, package)

    evidence = {
      "policy_id" => POLICY_ID, "package_sha256" => package_record.fetch("package_sha256"),
      "render_bundle_sha256" => release.fetch("render_bundle_sha256"),
      "media_review_sha256" => release.fetch("media_review_sha256"),
      "video_sha256" => manifest.dig("outputs", "episode.mp4"),
      "caption_sha256" => release.fetch("captions_sha256"), "article_url" => release.fetch("article_url")
    }
    REVIEW.new("automated_episode_release_clear", Digest::SHA256.hexdigest(JSON.generate(evidence)),
      captions.dup.force_encoding(Encoding::UTF_8), [].freeze)
  rescue JSON::ParserError, KeyError, SystemCallError, TypeError
    held("episode_release_verification_failed")
  end

  def clear_editorial_review!(asset)
    return false if asset.editorial_review && asset.editorial_review.reviewer != REVIEWER

    result = verify(asset)
    return false unless result.clear?

    review = asset.editorial_review || asset.build_editorial_review
    review.assign_attributes(
      decision: "publish", recording_quality: "complete", consent_status: "not_applicable",
      rights_status: "cleared", sensitive_content_status: "cleared", metadata_approved: true,
      reviewer: REVIEWER, rationale: "Policy #{POLICY_ID}; evidence SHA-256 #{result.evidence_sha256}.",
      reviewed_at: Time.current
    )
    review.save!
  rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotSaved
    false
  end

  def transcript_for(asset)
    result = verify(asset)
    return unless result.clear?

    cues = result.captions.gsub("\r\n", "\n").split(/\n\s*\n/).drop(1).filter_map do |block|
      lines = block.lines.map(&:strip).reject(&:empty?)
      text = lines.drop_while { |line| !line.include?(" --> ") }.drop(1).join(" ")
      text if text.present?
    end
    { text: cues.join(" "), vtt: result.captions }
  end

  private

  def valid_release_record?(release)
    return false unless release.is_a?(Hash)
    return false unless release.keys.sort == %w[
      article_slug article_url captions_sha256 media_review_sha256 package_id package_sha256
      policy_id render_bundle_id render_bundle_sha256
    ].sort
    return false unless release["policy_id"] == POLICY_ID
    return false unless release["package_id"].to_s.match?(EpisodePackageDraftStore::PACKAGE_ID)
    return false unless release["render_bundle_id"].to_s.match?(EpisodeRenderBundleReviewService::BUNDLE_ID)

    %w[package_sha256 render_bundle_sha256 media_review_sha256 captions_sha256].all? do |key|
      release[key].to_s.match?(/\A[a-f0-9]{64}\z/)
    end
  end

  def automated_package?(record, release)
    record && record["status"] == "approved_for_render" && record["package_sha256"] == release["package_sha256"] &&
      record.dig("review", "reviewer_kind") == "automated" &&
      record.dig("review", "policy_id") == "ramblin-aimblin-package-release-v1" &&
      record.dig("package", "series", "slug") == "ramblin-aimblin"
  end

  def valid_article_url?(url, slug)
    return false unless slug.to_s.match?(/\A[a-z0-9]+(?:-[a-z0-9]+)*\z/)

    uri = URI.parse(url.to_s)
    uri.is_a?(URI::HTTPS) && uri.host == ARTICLE_HOST && uri.path == "/ai/series/ramblin-aimblin/#{slug}/" && uri.query.nil? && uri.fragment.nil?
  rescue URI::InvalidURIError
    false
  end

  def read_bundle_record(directory, release)
    return if File.symlink?(directory) || !File.directory?(directory)

    manifest = JSON.parse(File.read(File.join(directory, "manifest.json")))
    review_path = File.join(directory, "review.json")
    review = JSON.parse(File.read(review_path))
    return unless manifest["episode_id"] == release["package_id"] &&
      manifest["package_sha256"] == release["package_sha256"] &&
      manifest["status"] == "rendered_pending_media_review" &&
      review["bundle_sha256"] == release["render_bundle_sha256"] &&
      review["status"] == "automated_media_review_clear" &&
      review["reviewer_kind"] == "automated" &&
      review["policy_id"] == EpisodeRenderBundleReviewService::AUTOMATED_POLICY_ID &&
      Digest::SHA256.file(review_path).hexdigest == release["media_review_sha256"]
    { "manifest" => manifest }
  end

  def asset_media_matches?(asset, manifest)
    path = asset.file_path.to_s
    return false unless File.file?(path) && !File.symlink?(path)

    Digest::SHA256.file(path).hexdigest == manifest.dig("outputs", "episode.mp4")
  end

  def captions_match_script?(captions, package)
    utf8 = captions.dup.force_encoding(Encoding::UTF_8)
    return false unless utf8.valid_encoding? && utf8.start_with?("WEBVTT")

    script = package.fetch("artifacts").find { |artifact| artifact["kind"] == "episode_script" }.fetch("content")
    cues = utf8.gsub("\r\n", "\n").split(/\n\s*\n/).drop(1).map do |block|
      lines = block.lines.map(&:strip).reject(&:empty?)
      lines.drop_while { |line| !line.include?(" --> ") }.drop(1).join(" ")
    end
    cues.any? && cues.all? { |cue| cue.present? && script.include?(cue) }
  end

  def held(*codes)
    REVIEW.new("held", nil, nil, codes.flatten.uniq.sort.freeze)
  end
end
