# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "securerandom"
require "time"
require_relative "pipeline_config_service"
require_relative "episode_public_domain_vault"

# Archives every used Public Domain / CC0 asset and per-episode provenance
# metadata into Google Drive alongside the published/staged Ramblin' & AImblin'
# videos: <cloud_base>/ramblin-aimblin/assets/.
class EpisodeDriveAssetArchiveService
  TARGET_SLUG = "ramblin-aimblin"

  Result = Data.define(:status, :episode_manifest_path, :archived_assets_count, :error_code) do
    def archived? = status == "archived"
  end

  def initialize(pd_vault: EpisodePublicDomainVault.new, archive_root: nil, clock: -> { Time.now.utc })
    @pd_vault = pd_vault
    @archive_root = archive_root
    @clock = clock
  end

  def archive(article_slug:, article_url:, episode_id:, package_sha256:, render_bundle_id:,
    render_bundle_sha256:, public_sources:, public_domain_assets:, voice_attributions: [])
    return error("invalid_article_slug") unless article_slug.to_s.match?(/\A[a-z0-9]+(?:-[a-z0-9]+)*\z/)

    root = resolve_archive_root
    return error("drive_archive_unavailable") unless root

    files_dir = File.join(root, "files")
    episodes_dir = File.join(root, "episodes")
    prepare_dir(root)
    prepare_dir(files_dir)
    prepare_dir(episodes_dir)

    vault_by_id = @pd_vault.list.index_by { |item| item.fetch("asset_id") }
    now_iso = @clock.call.utc.iso8601
    archived_entries = []

    Array(public_domain_assets).each do |asset|
      asset_id = asset.fetch("asset_id")
      sha256 = asset.fetch("sha256")
      vault_item = vault_by_id[asset_id]
      next unless vault_item && vault_item["sha256"] == sha256 && File.file?(vault_item.fetch("path"))

      ext = File.extname(vault_item.fetch("path")).downcase
      archive_filename = "#{asset_id}-#{sha256[0, 12]}#{ext}"
      destination = File.join(files_dir, archive_filename)
      return error("archive_file_symlink") if File.symlink?(destination)

      unless archived_copy_matches?(destination, sha256)
        copy_verified_asset(vault_item.fetch("path"), destination, sha256)
      end

      archived_entries << {
        "asset_id" => asset_id,
        "kind" => asset.fetch("kind"),
        "sha256" => sha256,
        "license" => asset.fetch("license"),
        "source_url" => asset.fetch("source_url"),
        "title" => asset.fetch("title"),
        "archive_file" => "files/#{archive_filename}"
      }
    end

    update_library_index(root, archived_entries, article_slug: article_slug, now_iso: now_iso)

    episode_record = {
      "schema_version" => "1.0",
      "article_slug" => article_slug,
      "article_url" => article_url,
      "episode_id" => episode_id,
      "package_sha256" => package_sha256,
      "render_bundle_id" => render_bundle_id,
      "render_bundle_sha256" => render_bundle_sha256,
      "archived_at" => now_iso,
      "public_sources" => Array(public_sources),
      "public_domain_assets" => archived_entries,
      "voice_attributions" => Array(voice_attributions)
    }
    episode_path = File.join(episodes_dir, "#{article_slug}.assets.json")
    write_json_atomic(episode_path, episode_record)

    Result.new("archived", episode_path, archived_entries.length, nil)
  rescue StandardError
    error("drive_asset_archive_failed")
  end

  private

  def archived_copy_matches?(path, sha256)
    File.file?(path) && Digest::SHA256.file(path).hexdigest == sha256
  rescue IO::TimeoutError, Errno::EDEADLK
    false
  end

  def copy_verified_asset(source, destination, sha256)
    raise "archive_source_hash_mismatch" unless Digest::SHA256.file(source).hexdigest == sha256

    tmp = "#{destination}.#{SecureRandom.hex(6)}.tmp"
    FileUtils.cp(source, tmp)
    File.chmod(0o600, tmp)
    File.rename(tmp, destination)
  ensure
    FileUtils.rm_f(tmp) if tmp
  end

  def resolve_archive_root
    return File.expand_path(@archive_root) if @archive_root

    base = PipelineConfigService.cloud_base
    return nil unless base && File.directory?(base)

    File.join(base, TARGET_SLUG, "assets")
  end

  def prepare_dir(path)
    raise "archive_dir_symlink" if File.symlink?(path)

    FileUtils.mkdir_p(path, mode: 0o700)
    File.chmod(0o700, path)
  end

  def update_library_index(root, archived_entries, article_slug:, now_iso:)
    library_path = File.join(root, "library.json")
    library = if File.file?(library_path) && !File.symlink?(library_path)
      JSON.parse(File.read(library_path))
    else
      { "schema_version" => "1.0", "series" => TARGET_SLUG, "assets" => {} }
    end
    assets_map = library["assets"].is_a?(Hash) ? library["assets"] : {}

    archived_entries.each do |entry|
      key = "#{entry.fetch("asset_id")}:#{entry.fetch("sha256")[0, 12]}"
      existing = assets_map[key].is_a?(Hash) ? assets_map[key] : entry.merge("first_archived_at" => now_iso, "used_in_episodes" => [])
      episodes = (Array(existing["used_in_episodes"]) + [article_slug]).uniq.sort
      assets_map[key] = existing.merge(entry).merge("used_in_episodes" => episodes, "last_used_at" => now_iso)
    end

    write_json_atomic(
      library_path,
      { "schema_version" => "1.0", "series" => TARGET_SLUG, "updated_at" => now_iso, "assets" => assets_map.sort.to_h }
    )
  end

  def write_json_atomic(path, payload)
    raise "archive_file_symlink" if File.symlink?(path)

    tmp = File.join(File.dirname(path), ".#{File.basename(path)}.#{SecureRandom.hex(6)}.tmp")
    File.binwrite(tmp, JSON.pretty_generate(payload) + "\n")
    File.chmod(0o600, tmp)
    File.rename(tmp, path)
  end

  def error(code)
    Result.new("held", nil, 0, code)
  end
end
