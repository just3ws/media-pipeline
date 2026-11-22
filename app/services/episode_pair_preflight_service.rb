# frozen_string_literal: true

require "digest"
require "cgi"
require "fileutils"
require "json"
require "nokogiri"
require "tempfile"
require "time"
require "uri"
require "pathname"
require_relative "episode_package_draft_store"
require_relative "episode_source_catalog_store"
require_relative "episode_package_contract"
require_relative "episode_render_bundle_review_service"
require_relative "youtube_client"
require_relative "youtube_quota_service"
require_relative "pipeline_config_service"
require_relative "episode_config"

class EpisodePairPreflightService
  SITE_ROOT = PipelineConfigService.site_build_root
  STORE_ROOT = EpisodeConfig.storage_path(:pair_preflights)
  PLAYLIST_ID = EpisodeConfig::PLAYLIST_ID
  URL_HOST = EpisodeConfig::SITE_URL_HOST
  RESULT = Data.define(:status, :preflight_id, :result_sha256, :error_codes) do
    def clear? = status == "preflight_clear"
  end

  def initialize(package_store: EpisodePackageDraftStore.new, catalog_store: EpisodeSourceCatalogStore,
    render_review: EpisodeRenderBundleReviewService.new, youtube: YoutubeClient.new,
    site_root: SITE_ROOT, store_root: STORE_ROOT, quota: YoutubeQuotaService,
    clock: -> { Time.now.utc })
    @package_store, @catalog_store, @render_review, @youtube = package_store, catalog_store, render_review, youtube
    @site_root, @store_root, @quota, @clock = File.expand_path(site_root), File.expand_path(store_root), quota, clock
  end

  def check(input, confirmed: false)
    errors = validate_input(input)
    return persist(input, "held", errors) unless errors.empty?
    return persist(input, "held", ["confirmation_required"]) unless confirmed == true

    record = @package_store.read(input.fetch("package_id"))
    package = record && record["package"]
    automated_release = record&.dig("review", "reviewer_kind") == "automated" &&
      record.dig("review", "policy_id") == "ramblin-aimblin-package-release-v1" &&
      package&.dig("series", "slug") == "ramblin-aimblin"
    return persist(input, "held", ["package_not_currently_approved"]) unless record &&
      record["status"] == "approved_for_render" && record["package_sha256"] == input["package_sha256"] &&
      EpisodePackageContract.validate(package, release_ready: true, source_catalog: @catalog_store.read,
        automated_release: automated_release).valid?

    return persist(input, "held", ["render_review_not_clear"]) unless @render_review.cleared?(
      bundle_id: input["bundle_id"], expected_bundle_sha256: input["bundle_sha256"]
    )

    errors = article_errors(package, input)
    return persist(input, "held", errors) unless errors.empty?

    video_ids = [input.fetch("anchor_video_id"), *input.fetch("short_video_ids")].uniq
    lookup_cost = PipelineConfigService.quota_costs.fetch("video_batch_lookup", 1)
    playlist_cost = PipelineConfigService.quota_costs.fetch("playlist_lookup", 1)
    return persist(input, "held", ["quota_unavailable"]) unless @quota.can_afford?(lookup_cost + playlist_cost, upload_required: false)

    remote = @youtube.get_videos(video_ids).index_by { |video| video.dig("id") }
    errors = video_ids.filter_map { |id| "remote_video_missing" unless remote[id] }.uniq
    if errors.empty?
      anchor = remote.fetch(input["anchor_video_id"])
      errors << "anchor_not_private_or_unlisted" unless %w[private unlisted].include?(anchor.dig("status", "privacyStatus"))
      errors << "anchor_description_missing_article" unless anchor.dig("snippet", "description").to_s.include?(input.fetch("article_url"))
      errors << "anchor_description_missing_disclosure" unless anchor.dig("snippet", "description").to_s.include?(package.dig("release", "ai_disclosure").to_s)
      errors << "anchor_playlist_mismatch" unless @youtube.playlist_contains_video?(PLAYLIST_ID, input["anchor_video_id"])
      input.fetch("short_video_ids").each do |id|
        short = remote[id]
        next unless short

        errors << "short_not_private_or_unlisted" unless %w[private unlisted].include?(short.dig("status", "privacyStatus"))
        errors << "short_description_missing_disclosure" unless short.dig("snippet", "description").to_s.include?(package.dig("release", "ai_disclosure").to_s)
      end
    end
    errors << "short_related_video_attestation_missing" if input.fetch("short_video_ids").any? && input["related_video_confirmed"] != true
    persist(input, errors.empty? ? "preflight_clear" : "held", errors)
  rescue StandardError
    persist(input, "held", ["preflight_read_failed"])
  end

  private

  def validate_input(input)
    return ["invalid_input"] unless input.is_a?(Hash) && input.keys.sort == %w[
      anchor_video_id article_url bundle_id bundle_sha256 package_id package_sha256 related_video_confirmed short_video_ids
    ].sort
    errors = []
    errors << "invalid_package_id" unless input["package_id"].to_s.match?(EpisodePackageDraftStore::PACKAGE_ID)
    errors << "invalid_package_hash" unless sha?(input["package_sha256"])
    errors << "invalid_bundle_id" unless input["bundle_id"].to_s.match?(EpisodeRenderBundleReviewService::BUNDLE_ID)
    errors << "invalid_bundle_hash" unless sha?(input["bundle_sha256"])
    errors << "invalid_anchor_video_id" unless video_id?(input["anchor_video_id"])
    errors << "article_url_invalid" unless valid_article_url?(input["article_url"])
    shorts = input["short_video_ids"]
    errors << "invalid_short_video_ids" unless shorts.is_a?(Array) && shorts.length <= 20 && shorts.all? { |id| video_id?(id) } && shorts.uniq == shorts
    errors << "invalid_related_video_attestation" unless [true, false].include?(input["related_video_confirmed"])
    errors
  end

  def article_errors(package, input)
    uri = URI.parse(input.fetch("article_url"))

    root = Pathname.new(@site_root).realpath
    article = Pathname.new(File.join(root.to_s, uri.path.delete_prefix("/"), "index.html"))
    return ["article_not_built"] unless article.file? && !article.symlink? && article.realpath.to_s.start_with?("#{root}/")

    raw_html = File.read(article)
    html = CGI.unescapeHTML(raw_html)
    visible_text = Nokogiri::HTML(html).text.tr("’‘", "''").gsub(/\s+/, " ")
    errors = []
    errors << "article_anchor_missing" unless html.include?("youtube.com/watch?v=#{input.fetch("anchor_video_id")}")
    errors << "article_playlist_missing" unless html.include?("youtube.com/playlist?list=#{PLAYLIST_ID}")
    disclosure = Nokogiri::HTML(package.dig("release", "ai_disclosure").to_s).text.tr("’‘", "''").gsub(/\s+/, " ")
    errors << "article_disclosure_missing" unless visible_text.include?(disclosure)
    package.fetch("sources").each { |source| errors << "article_source_missing" unless html.include?(source.fetch("canonical_url")) }
    input.fetch("short_video_ids").each do |id|
      errors << "article_short_missing" unless html.include?("youtube.com/shorts/#{id}")
    end
    errors
  rescue URI::InvalidURIError, Errno::ENOENT, SystemCallError
    ["article_unavailable"]
  end

  def persist(input, status, errors)
    id = "pair-#{Digest::SHA256.hexdigest(JSON.generate(input))[0, 24]}"
    result = { "schema_version" => "1.0", "preflight_id" => id, "status" => status,
      "checked_at" => @clock.call.utc.iso8601, "package_id" => input.is_a?(Hash) ? input["package_id"] : nil,
      "package_sha256" => input.is_a?(Hash) ? input["package_sha256"] : nil,
      "article_url" => input.is_a?(Hash) ? input["article_url"] : nil,
      "bundle_id" => input.is_a?(Hash) ? input["bundle_id"] : nil,
      "bundle_sha256" => input.is_a?(Hash) ? input["bundle_sha256"] : nil,
      "anchor_video_id" => input.is_a?(Hash) ? input["anchor_video_id"] : nil,
      "short_video_ids" => input.is_a?(Hash) ? input["short_video_ids"] : nil,
      "error_codes" => errors.uniq }.compact
    FileUtils.mkdir_p(@store_root, mode: 0o700)
    File.chmod(0o700, @store_root)
    path = File.join(@store_root, "#{id}.json")
    Tempfile.create(["pair-preflight", ".tmp"], @store_root) do |file|
      file.chmod(0o600)
      file.write(JSON.pretty_generate(result) + "\n")
      file.flush
      file.fsync
      File.rename(file.path, path)
    end
    RESULT.new(status, id, Digest::SHA256.file(path).hexdigest, errors.uniq)
  rescue SystemCallError
    RESULT.new("held", nil, nil, ["preflight_record_write_failed"])
  end

  def sha?(value) = value.is_a?(String) && value.match?(/\A[a-f0-9]{64}\z/)
  def video_id?(value) = value.is_a?(String) && value.match?(/\A[A-Za-z0-9_-]{11}\z/)

  def valid_article_url?(value)
    uri = URI.parse(value.to_s)
    uri.is_a?(URI::HTTPS) && uri.host == URL_HOST &&
      uri.path.match?(%r{\A/ai/[a-z0-9/-]+/\z}) && uri.query.nil? && uri.fragment.nil?
  rescue URI::InvalidURIError
    false
  end
end
