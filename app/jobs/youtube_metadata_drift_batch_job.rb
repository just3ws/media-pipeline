# frozen_string_literal: true

# Best-effort, quota-safe metadata drift reconciliation job.
# Processes drifted processed videos from most recent to oldest in bounded
# blocks, stopping immediately if remaining YouTube quota drops below the
# reserve threshold so publishing and sync jobs are never starved.
class YoutubeMetadataDriftBatchJob < ApplicationJob
  queue_as :default
  limits_concurrency to: 1, key: -> { "youtube_metadata_drift_batch" }, duration: 30.minutes

  ESTIMATED_UPDATE_COST = 50

  def perform(
    batch_limit: PipelineConfigService.drift_batch_limit,
    min_quota_reserve: PipelineConfigService.drift_min_quota_reserve,
    client: YoutubeClient.new
  )
    remaining = YoutubeQuotaService.remaining_units.to_i
    if remaining < min_quota_reserve + ESTIMATED_UPDATE_COST
      Rails.logger.info("YoutubeMetadataDriftBatchJob: skipping batch (remaining=#{remaining}u < reserve=#{min_quota_reserve}u)")
      return { updated: 0, errors: 0, skipped_quota: true }
    end

    updated = 0
    errors = 0

    candidates.each do |yt|
      break if updated >= batch_limit

      remaining = YoutubeQuotaService.remaining_units.to_i
      break if remaining < min_quota_reserve + ESTIMATED_UPDATE_COST

      asset = yt.media_asset
      next unless asset&.processed?
      next if asset.sidecar_data.to_h.dig("title_review", "status") == "review_required"

      fields = yt.drift_against_asset(asset)
      next if fields.empty?

      begin
        asset.sync_to_youtube!(client: client)
        yt.update!(
          title: asset.title.presence || yt.title,
          description: asset.description.to_s,
          privacy_status: asset.privacy.presence || yt.privacy_status
        )
        asset.record_event!("youtube_drift_batch_synced", details: { "fields" => fields, "source" => "youtube_metadata_drift_batch" })
        updated += 1
      rescue StandardError => e
        errors += 1
        Rails.logger.warn("YoutubeMetadataDriftBatchJob: best-effort skip for asset ##{asset.id} (#{yt.video_id}): #{e.message}")
      end
    end

    Rails.logger.info("YoutubeMetadataDriftBatchJob: completed batch (updated=#{updated}, errors=#{errors})")
    { updated: updated, errors: errors, skipped_quota: false }
  end

  private

  def candidates
    scope = YoutubeVideo.present_on_youtube
                        .includes(media_asset: :media_target)
                        .where.not(media_asset_id: nil)
    if (channel_id = canonical_channel_id)
      scope = scope.where(channel_id: [nil, "", channel_id])
    end
    scope.order(published_at: :desc, media_asset_id: :desc)
  end

  def canonical_channel_id
    YoutubeVideo.where.not(media_asset_id: nil)
                .where.not(channel_id: [nil, ""])
                .group(:channel_id)
                .count
                .max_by { |_, count| count }
                &.first
  end
end
