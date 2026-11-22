# frozen_string_literal: true

require "json"
require "json_schemer"
require_relative "episode_config"
require_relative "private_json_store"

class EpisodeSourceCatalogStore
  include PrivateJsonStore

  CATALOG_PATH = EpisodeConfig.storage_path(:source_catalog)
  LOCK_PATH = EpisodeConfig.storage_path(:source_catalog_lock)
  SCHEMA_PATH = EpisodeConfig.schema_path("episode-source-catalog.v1.schema.json")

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

  def with_lock(mode, &)
    with_private_lock(@lock_path, mode, &)
  end

  def read_unlocked
    catalog = read_private_json(@catalog_path, symlink_error: "catalog_invalid")
    return nil unless catalog
    raise "catalog_invalid" unless schema.validate(catalog).none?
    source_ids = catalog.fetch("sources").map { |source| source.fetch("source_id") }
    raise "catalog_invalid" unless source_ids.uniq.length == source_ids.length

    catalog
  rescue ArgumentError, JSON::ParserError, KeyError
    raise "catalog_invalid"
  end

  def write_unlocked(catalog)
    raise "catalog_invalid" unless schema.validate(catalog).none?
    source_ids = catalog.fetch("sources").map { |source| source.fetch("source_id") }
    raise "catalog_invalid" unless source_ids.uniq.length == source_ids.length

    atomic_write_private_json(@catalog_path, catalog, prefix: "episode-source-catalog")
    true
  end

  def schema
    @schema ||= JSONSchemer.schema(JSON.parse(File.read(@schema_path)))
  end
end
