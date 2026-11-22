# frozen_string_literal: true

require "json"
require "fileutils"
require "time"
require_relative "episode_config"

class EpisodeSourceDrawLedger
  LEDGER_PATH = EpisodeConfig.storage_path(:source_draws)

  class << self
    def append(draw, path: LEDGER_PATH, recorded_at: Time.now.utc)
      return false unless recordable?(draw)
      return false unless path.is_a?(String)

      expanded_path = File.expand_path(path)
      storage_root = File.expand_path(File.dirname(LEDGER_PATH))
      return false unless expanded_path.start_with?("#{storage_root}#{File::SEPARATOR}")

      FileUtils.mkdir_p(File.dirname(expanded_path), mode: 0o700)
      real_storage_root = File.realpath(storage_root)
      real_parent = File.realpath(File.dirname(expanded_path))
      within_storage = real_parent == real_storage_root || real_parent.start_with?("#{real_storage_root}#{File::SEPARATOR}")
      return false unless within_storage
      return false if File.symlink?(expanded_path)

      record = {
        "schema_version" => "1.0",
        "status" => draw.status,
        "draw_id" => draw.draw_id,
        "snapshot_id" => draw.snapshot_id,
        "seed" => draw.seed,
        "filters" => draw.filters,
        "limit" => draw.limit,
        "ranked_source_ids" => draw.ranked_source_ids,
        "selected_source_ids" => draw.selected_sources.map { |source| source.fetch("source_id") },
        "recorded_at" => recorded_at.utc.iso8601
      }
      line = JSON.generate(record) + "\n"
      File.open(expanded_path, File::WRONLY | File::CREAT | File::APPEND, 0o600) do |file|
        file.chmod(0o600)
        file.flock(File::LOCK_EX)
        written = file.write(line)
        file.flush
        file.fsync
        written == line.bytesize
      end
    rescue SystemCallError, IOError, JSON::GeneratorError
      false
    end

    private

    def recordable?(draw)
      draw.respond_to?(:draw_id) && draw.draw_id.is_a?(String) &&
        %w[draw_ready no_eligible_sources].include?(draw.status) &&
        draw.ranked_source_ids.is_a?(Array) && draw.selected_sources.is_a?(Array)
    end
  end
end
