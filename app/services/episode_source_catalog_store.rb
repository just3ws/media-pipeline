# frozen_string_literal: true

require "fileutils"
require "json"
require "json_schemer"
require "tempfile"

class EpisodeSourceCatalogStore
  CATALOG_PATH = File.expand_path("../../storage/episode-source-catalog.json", __dir__)
  LOCK_PATH = File.expand_path("../../storage/.episode-source-catalog.lock", __dir__)
  SCHEMA_PATH = File.expand_path("../../docs/schemas/episode-source-catalog.v1.schema.json", __dir__)

  class << self
    def read = default.read
    def update(&block) = default.update(&block)
    def replace(catalog, expected_snapshot_id:) = default.replace(catalog, expected_snapshot_id: expected_snapshot_id)

    private

    def default
      @default ||= new
    end
  end

  def initialize(catalog_path: CATALOG_PATH, lock_path: LOCK_PATH, schema_path: SCHEMA_PATH)
    @catalog_path = File.expand_path(catalog_path)
    @lock_path = File.expand_path(lock_path)
    @schema_path = File.expand_path(schema_path)
  end

  def read
    with_lock(File::LOCK_SH) { read_unlocked }
  end

  def update
    with_lock(File::LOCK_EX) do
      catalog = read_unlocked
      updated, result = yield(catalog)
      write_unlocked(updated) if updated
      result
    end
  end

  def replace(catalog, expected_snapshot_id:)
    update do |current|
      current_snapshot_id = current && current["snapshot_id"]
      next [nil, false] unless current_snapshot_id == expected_snapshot_id

      [catalog, true]
    end
  end

  private

  def with_lock(mode)
    FileUtils.mkdir_p(File.dirname(@lock_path), mode: 0o700)
    File.open(@lock_path, File::RDWR | File::CREAT, 0o600) do |lock|
      lock.chmod(0o600)
      lock.flock(mode)
      yield
    end
  end

  def read_unlocked
    return nil unless File.exist?(@catalog_path)
    raise "catalog_invalid" if File.symlink?(@catalog_path)

    catalog = JSON.parse(File.read(@catalog_path))
    raise "catalog_invalid" unless schema.validate(catalog).none?
    source_ids = catalog.fetch("sources").map { |source| source.fetch("source_id") }
    raise "catalog_invalid" unless source_ids.uniq.length == source_ids.length

    catalog
  rescue JSON::ParserError, KeyError
    raise "catalog_invalid"
  end

  def write_unlocked(catalog)
    raise "catalog_invalid" unless schema.validate(catalog).none?
    source_ids = catalog.fetch("sources").map { |source| source.fetch("source_id") }
    raise "catalog_invalid" unless source_ids.uniq.length == source_ids.length

    FileUtils.mkdir_p(File.dirname(@catalog_path), mode: 0o700)
    Tempfile.create(["episode-source-catalog", ".json"], File.dirname(@catalog_path)) do |temporary|
      temporary.chmod(0o600)
      temporary.write(JSON.pretty_generate(catalog))
      temporary.write("\n")
      temporary.flush
      temporary.fsync
      File.rename(temporary.path, @catalog_path)
    end
    File.chmod(0o600, @catalog_path)
    true
  end

  def schema
    @schema ||= JSONSchemer.schema(JSON.parse(File.read(@schema_path)))
  end
end
