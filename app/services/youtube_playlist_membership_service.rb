# frozen_string_literal: true

# Operator-only playlist membership changes (add, remove, move) for existing
# YouTube videos. Dry-run performs no API calls. Apply mode checks the quota
# ledger before each video and stops cleanly when the next video's worst-case
# cost exceeds the remaining units, reporting done and remaining IDs.
class YoutubePlaylistMembershipService
  ACTIONS = %w[add remove move].freeze
  DELETE_COST = 50

  Result = Struct.new(:action, :apply, :from, :to, :done, :skipped, :remaining, :failed, :stopped_reason, keyword_init: true) do
    def to_h
      super.transform_keys(&:to_s)
    end
  end

  def self.video_cost(action)
    costs = PipelineConfigService.quota_costs
    lookup = (costs["playlist_lookup"] || 1).to_i
    insert = (costs["playlist_insert"] || 50).to_i
    add = lookup + insert
    remove = lookup + DELETE_COST
    { "add" => add, "remove" => remove, "move" => add + remove }.fetch(action)
  end

  def initialize(action:, video_ids:, from: nil, to: nil, apply: false, client: nil, quota: YoutubeQuotaService)
    raise ArgumentError, "Unknown action #{action}" unless ACTIONS.include?(action)
    raise ArgumentError, "--to is required for #{action}" if %w[add move].include?(action) && to.blank?
    raise ArgumentError, "--from is required for #{action}" if %w[remove move].include?(action) && from.blank?
    raise ArgumentError, "--from and --to must differ" if action == "move" && from == to
    raise ArgumentError, "At least one video ID is required" if video_ids.empty?

    @action = action
    @video_ids = video_ids.uniq
    @from = from
    @to = to
    @apply = apply
    @client = client
    @quota = quota
  end

  def call
    result = Result.new(action: @action, apply: @apply, from: @from, to: @to, done: [], skipped: [], remaining: [], failed: [], stopped_reason: nil)
    unless @apply
      result.remaining = @video_ids
      return result
    end

    cost = self.class.video_cost(@action)
    @video_ids.each_with_index do |video_id, index|
      unless @quota.can_afford?(cost)
        result.remaining = @video_ids[index..]
        result.stopped_reason = "quota: next video needs up to #{cost} units, #{@quota.remaining_units} remaining (resets #{@quota.next_reset_time.iso8601})"
        break
      end

      begin
        changed = process(video_id)
        (changed ? result.done : result.skipped) << video_id
      rescue StandardError => e
        result.failed << { "video_id" => video_id, "error" => e.message }
        result.remaining = @video_ids[(index + 1)..]
        result.stopped_reason = "error on #{video_id}"
        break
      end
    end
    result
  end

  private

  def client
    @client ||= YoutubeClient.new
  end

  # Returns true when any remote change was made, false when already correct.
  def process(video_id)
    changed = false
    if %w[add move].include?(@action) && !client.playlist_contains_video?(@to, video_id)
      client.add_playlist_item(@to, video_id)
      changed = true
    end
    if %w[add move].include?(@action)
      MediaAsset.where(video_id: video_id).where.not(youtube_playlist_id: @to).find_each { |asset| asset.update!(youtube_playlist_id: @to) }
    end
    if %w[remove move].include?(@action)
      item_id = client.find_playlist_item_id(@from, video_id)
      if item_id
        client.delete_playlist_item(item_id)
        changed = true
      end
      MediaAsset.where(video_id: video_id, youtube_playlist_id: @from).find_each { |asset| asset.update!(youtube_playlist_id: nil) } if @action == "remove"
    end
    changed
  end
end
