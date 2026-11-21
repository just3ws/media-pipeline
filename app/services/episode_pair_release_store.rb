# frozen_string_literal: true

require "fileutils"
require "json"

# Private mode-0700/0600 locked atomic JSON store for resumable Ramblin' &
# AImblin' paired article+video release transactions and rollback state.
# Persists IDs, hashes, policy identifiers, and fixed reason codes only.
class EpisodePairReleaseStore
  STATES = %w[
    pending
    article_staged
    video_published
    verified
    released
    rolling_back
    rolled_back
    rollback_failed
  ].freeze

  def initialize(root: Rails.root.join("storage", "episode_pair_releases").to_s)
    @root = File.expand_path(root)
  end

  def read(release_id)
    path = release_path(release_id)
    return nil unless File.file?(path)

    JSON.parse(File.read(path))
  end

  def write(release_id, record)
    validate_record!(record)
    FileUtils.mkdir_p(@root)
    FileUtils.chmod(0o700, @root)

    path = release_path(release_id)
    tmp_path = "#{path}.tmp.#{Process.pid}.#{Thread.current.object_id}"
    File.open(tmp_path, File::WRONLY | File::CREAT | File::TRUNC, 0o600) do |file|
      file.flock(File::LOCK_EX)
      file.write(JSON.pretty_generate(record))
      file.fsync
    end
    File.rename(tmp_path, path)
    FileUtils.chmod(0o600, path)
    record
  ensure
    FileUtils.rm_f(tmp_path) if defined?(tmp_path) && tmp_path && File.exist?(tmp_path)
  end

  private

  def release_path(release_id)
    safe_id = release_id.to_s
    raise ArgumentError, "invalid_release_id" unless safe_id.match?(/\A[a-zA-Z0-9_-]{4,80}\z/)

    candidate = File.expand_path(File.join(@root, "#{safe_id}.json"))
    raise ArgumentError, "path_outside_store" unless candidate.start_with?("#{@root}/")

    candidate
  end

  def validate_record!(record)
    raise ArgumentError, "invalid_record" unless record.is_a?(Hash)
    raise ArgumentError, "invalid_state" unless STATES.include?(record["state"].to_s)
  end
end
