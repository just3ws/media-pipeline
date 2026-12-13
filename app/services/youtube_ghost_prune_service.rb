# frozen_string_literal: true

# Quota-safe pruner for abandoned 0-second resumable upload drafts
# (uploadStatus == "uploaded", duration == "P0D", no linked MediaAsset).
class YoutubeGhostPruneService
  ESTIMATED_DELETE_COST = 50

  def initialize(
    client: YoutubeClient.new,
    min_quota_reserve: PipelineConfigService.drift_min_quota_reserve,
    batch_limit: 40
  )
    @client = client
    @min_quota_reserve = min_quota_reserve
    @batch_limit = batch_limit
  end

  def call(dry_run: true)
    candidates = YoutubeVideo.where(upload_status: "uploaded", duration_seconds: [nil, 0], media_asset_id: nil, missing_on_youtube_at: nil)
                             .where.not(video_id: %w[DwM2hv9GB4I _svy7VDAy_A])
                             .order(published_at: :desc)
                             .limit(@batch_limit * 2)
                             .to_a

    if dry_run
      return {
        dry_run: true,
        total_candidates: candidates.size,
        planned_ids: candidates.first(@batch_limit).map(&:video_id),
        deleted: 0,
        errors: 0
      }
    end

    deleted = 0
    errors = 0

    remote_by_id = @client.get_videos(candidates.map(&:video_id), force_refresh: true)
                          .each_with_object({}) { |v, h| h[v["id"]] = v }

    candidates.each do |yt|
      break if deleted >= @batch_limit
      break if YoutubeQuotaService.remaining_units.to_i < @min_quota_reserve + ESTIMATED_DELETE_COST

      remote = remote_by_id[yt.video_id]
      if remote.nil?
        yt.update!(missing_on_youtube_at: Time.current)
        next
      end

      next unless remote.dig("status", "uploadStatus") == "uploaded"
      next unless remote.dig("contentDetails", "duration") == "P0D"
      next if remote.dig("snippet", "liveBroadcastContent") == "upcoming"

      begin
        @client.delete_video(yt.video_id)
        yt.update!(missing_on_youtube_at: Time.current)
        deleted += 1
      rescue StandardError => e
        errors += 1
        Rails.logger.warn("YoutubeGhostPruneService: skip #{yt.video_id}: #{e.message}")
      end
    end

    { dry_run: false, deleted: deleted, errors: errors, remaining_quota: YoutubeQuotaService.remaining_units.to_i }
  end
end
