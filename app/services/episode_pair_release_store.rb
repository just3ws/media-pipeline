# frozen_string_literal: true

require_relative "episode_config"
require_relative "private_json_store"

# Private mode-0700/0600 locked atomic JSON store for resumable Ramblin' &
# AImblin' paired article+video release transactions and rollback state.
# Persists IDs, hashes, policy identifiers, and fixed reason codes only.
class EpisodePairReleaseStore
  include PrivateJsonStore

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

  def initialize(root: EpisodeConfig.storage_path(:pair_releases))
    @root = File.expand_path(root)
    @lock_path = File.join(@root, ".episode-pair-releases.lock")
  end

  def read(release_id)
    read_private_json(release_path(release_id))
  end

  def write(release_id, record)
    validate_record!(record)
    with_private_lock(@lock_path) do
      atomic_write_private_json(release_path(release_id), record, prefix: "episode-pair-release")
    end
  end

  private

  def release_path(release_id)
    safe_id = release_id.to_s
    raise ArgumentError, "invalid_release_id" unless safe_id.match?(/\A[a-zA-Z0-9_-]{4,80}\z/)

    safe_store_child_path(@root, "#{safe_id}.json")
  end

  def validate_record!(record)
    raise ArgumentError, "invalid_record" unless record.is_a?(Hash)
    raise ArgumentError, "invalid_state" unless STATES.include?(record["state"].to_s)
  end
end
