# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "tempfile"
require "time"
require "uri"
require_relative "episode_config"

# Local curated Public Domain / CC0 asset vault for Ramblin' & AImblin'.
# Stores verified images and audio files with mode 0600 and exact SHA-256
# provenance so unattended 7-hour renders never rely on live web scraping.
class EpisodePublicDomainVault
  VAULT_ROOT = EpisodeConfig.storage_path(:pd_assets)
  ALLOWED_LICENSES = %w[CC0-1.0 PD-USGov PD-Old PD-Mark].freeze
  ALLOWED_KINDS = %w[image audio].freeze
  IMAGE_EXTENSIONS = %w[.jpg .jpeg .png .webp].freeze
  AUDIO_EXTENSIONS = %w[.wav .mp3 .m4a .aac .flac].freeze
  ALLOWED_FETCH_HOSTS = %w[
    upload.wikimedia.org
    tile.loc.gov
    cdn.loc.gov
    ids.si.edu
    images-assets.nasa.gov
    cdn.freesound.org
    archive.org
  ].freeze
  ASSET_ID_PATTERN = /\A[a-z0-9][a-z0-9-]{2,63}\z/
  TAG_PATTERN = /\A[a-z0-9][a-z0-9_-]{0,31}\z/
  MAX_ASSET_BYTES = 25_000_000

  Result = Data.define(:status, :asset, :error_code) do
    def ok? = status == "registered"
  end

  def initialize(vault_root: VAULT_ROOT, clock: -> { Time.now.utc })
    @vault_root = File.expand_path(vault_root)
    @clock = clock
  end

  def register(file_path:, asset_id:, kind:, license:, source_url:, title:, tags: [])
    return error("invalid_asset_id") unless asset_id.is_a?(String) && asset_id.match?(ASSET_ID_PATTERN)
    return error("invalid_kind") unless ALLOWED_KINDS.include?(kind)
    return error("invalid_license") unless ALLOWED_LICENSES.include?(license)
    return error("invalid_source_url") unless valid_source_url?(source_url)
    return error("invalid_title") unless title.is_a?(String) && !title.strip.empty? && title.bytesize <= 200
    return error("invalid_file") unless valid_source_file?(file_path, kind)

    normalized_tags = normalize_tags(tags)
    return error("invalid_tags") if normalized_tags.nil?

    prepare_vault_root
    extension = File.extname(file_path).downcase
    filename = "#{asset_id}#{extension}"
    destination = File.join(@vault_root, filename)
    return error("asset_destination_symlink") if File.symlink?(destination)

    FileUtils.copy_file(file_path, destination)
    File.chmod(0o600, destination)
    sha256 = Digest::SHA256.file(destination).hexdigest

    entry = {
      "asset_id" => asset_id,
      "kind" => kind,
      "filename" => filename,
      "sha256" => sha256,
      "license" => license,
      "source_url" => source_url.strip,
      "title" => title.strip,
      "tags" => normalized_tags,
      "registered_at" => @clock.call.utc.iso8601
    }

    manifest = read_manifest
    assets = manifest.fetch("assets").reject { |item| item["asset_id"] == asset_id }
    assets << entry
    assets.sort_by! { |item| item.fetch("asset_id") }
    write_manifest(manifest.merge("assets" => assets, "updated_at" => @clock.call.utc.iso8601))

    Result.new("registered", entry.merge("path" => destination), nil)
  rescue SystemCallError, JSON::ParserError
    error("vault_write_failed")
  end

  def list(kind: nil, tag: nil)
    return [] unless File.directory?(@vault_root) && !File.symlink?(@vault_root)

    manifest = read_manifest
    manifest.fetch("assets").filter_map do |entry|
      next unless verified_entry?(entry)
      next if kind && entry["kind"] != kind
      next if tag && !Array(entry["tags"]).include?(tag.to_s.downcase)

      entry.merge("path" => File.join(@vault_root, entry.fetch("filename")))
    end
  rescue JSON::ParserError, KeyError, SystemCallError
    []
  end

  def select_for_beat(kind:, query_text:, seed: "", beat_index: 0)
    candidates = list(kind: kind)
    return nil if candidates.empty?

    tokens = query_text.to_s.downcase.scan(/[a-z0-9]{3,}/).uniq
    scored = candidates.map do |entry|
      tags = Array(entry["tags"])
      title_tokens = entry["title"].to_s.downcase.scan(/[a-z0-9]{3,}/)
      score = (tags & tokens).length * 3 + (title_tokens & tokens).length
      [score, entry]
    end

    max_score = scored.map(&:first).max
    pool = scored.select { |score, _| score == max_score }.map(&:last)
    slot = Digest::SHA256.hexdigest("#{seed}:#{kind}:#{beat_index}")[0, 8].to_i(16)
    pool[slot % pool.length]
  end

  private

  def valid_source_url?(url)
    uri = URI.parse(url.to_s.strip)
    uri.is_a?(URI::HTTPS) && !uri.host.to_s.empty?
  rescue URI::InvalidURIError
    false
  end

  def valid_source_file?(path, kind)
    return false unless path.is_a?(String) && File.file?(path) && !File.symlink?(path)
    return false unless File.size(path).between?(1, MAX_ASSET_BYTES)

    ext = File.extname(path).downcase
    allowed = kind == "image" ? IMAGE_EXTENSIONS : AUDIO_EXTENSIONS
    allowed.include?(ext)
  rescue SystemCallError
    false
  end

  def normalize_tags(tags)
    list = Array(tags).map { |t| t.to_s.strip.downcase }.reject(&:empty?).uniq.sort
    return nil if list.length > 20 || list.any? { |t| !t.match?(TAG_PATTERN) }

    list
  end

  def verified_entry?(entry)
    return false unless entry.is_a?(Hash)
    return false unless ALLOWED_KINDS.include?(entry["kind"]) && ALLOWED_LICENSES.include?(entry["license"])
    return false unless entry["asset_id"].is_a?(String) && entry["asset_id"].match?(ASSET_ID_PATTERN)
    return false unless entry["sha256"].is_a?(String) && entry["sha256"].match?(/\A[a-f0-9]{64}\z/)

    filename = entry["filename"].to_s
    return false if filename.empty? || filename.include?(File::SEPARATOR) || filename.include?("..")

    path = File.join(@vault_root, filename)
    return false unless File.file?(path) && !File.symlink?(path)
    return false unless (File.stat(path).mode & 0o077).zero?

    Digest::SHA256.file(path).hexdigest == entry["sha256"]
  rescue SystemCallError
    false
  end

  def prepare_vault_root
    FileUtils.mkdir_p(@vault_root, mode: 0o700)
    raise "vault_root_symlink" if File.symlink?(@vault_root)

    File.chmod(0o700, @vault_root)
  end

  def manifest_path
    File.join(@vault_root, "manifest.json")
  end

  def read_manifest
    return { "schema_version" => "1.0", "assets" => [] } unless File.file?(manifest_path) && !File.symlink?(manifest_path)

    parsed = JSON.parse(File.read(manifest_path))
    parsed.is_a?(Hash) && parsed["assets"].is_a?(Array) ? parsed : { "schema_version" => "1.0", "assets" => [] }
  end

  def write_manifest(payload)
    Tempfile.create([".pd-manifest-", ".tmp"], @vault_root) do |tmp|
      tmp.chmod(0o600)
      tmp.write(JSON.pretty_generate(payload) + "\n")
      tmp.flush
      tmp.fsync
      File.rename(tmp.path, manifest_path)
    end
    File.chmod(0o600, manifest_path)
  end

  def error(code)
    Result.new("held", nil, code)
  end
end
