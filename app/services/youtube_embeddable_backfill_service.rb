# frozen_string_literal: true

require "json"
require "yaml"

# Quota-safe backfill that flips YouTube status.embeddable from false to true,
# prioritizing episodes in The Sound Above sequence-manifest.json order before
# processing remaining video_assets.yml entries.
class YoutubeEmbeddableBackfillService
  ESTIMATED_UPDATE_COST = 50

  def initialize(
    client: YoutubeClient.new,
    video_assets_path: PipelineConfigService.video_assets_path,
    sequence_manifest_path: File.join(PipelineConfigService.site_root, "obs/curation/sequence-manifest.json"),
    min_quota_reserve: PipelineConfigService.drift_min_quota_reserve,
    batch_limit: PipelineConfigService.drift_batch_limit
  )
    @client = client
    @video_assets_path = video_assets_path
    @sequence_manifest_path = sequence_manifest_path
    @min_quota_reserve = min_quota_reserve
    @batch_limit = batch_limit
  end

  def call(dry_run: false)
    ordered_ids = prioritized_video_ids
    return empty_result if ordered_ids.empty?

    unless dry_run
      remaining = YoutubeQuotaService.remaining_units.to_i
      if remaining < @min_quota_reserve + ESTIMATED_UPDATE_COST
        Rails.logger.info("YoutubeEmbeddableBackfillService: skipping batch (remaining=#{remaining}u < reserve=#{@min_quota_reserve}u)")
        return empty_result.merge(skipped_quota: true)
      end
    end

    my_channel_id = @client.get_channel_info["id"]
    videos = @client.get_videos(ordered_ids, force_refresh: !dry_run)
    by_id = videos.each_with_object({}) { |v, h| h[v["id"]] = v }

    candidates = ordered_ids.filter_map do |id|
      v = by_id[id]
      next unless v
      next unless v.dig("snippet", "channelId") == my_channel_id
      next unless v.dig("status", "embeddable") == false

      v
    end

    if dry_run
      return {
        updated: 0,
        errors: 0,
        skipped_quota: false,
        remaining_non_embeddable: candidates.size,
        planned_ids: candidates.first(@batch_limit).map { |v| v["id"] }
      }
    end

    updated = 0
    errors = 0

    candidates.each do |v|
      break if updated >= @batch_limit

      remaining = YoutubeQuotaService.remaining_units.to_i
      break if remaining < @min_quota_reserve + ESTIMATED_UPDATE_COST

      video_id = v["id"]
      begin
        @client.update_video(
          video_id,
          { "status" => (v["status"] || {}).merge("embeddable" => true) }
        )
        if (asset = MediaAsset.find_by(video_id: video_id))
          asset.record_event!(
            "youtube_embeddable_enabled",
            details: { "video_id" => video_id, "source" => "youtube_embeddable_backfill" }
          )
        end
        updated += 1
      rescue StandardError => e
        errors += 1
        Rails.logger.warn("YoutubeEmbeddableBackfillService: skip #{video_id}: #{e.message}")
      end
    end

    remaining_count = [candidates.size - updated, 0].max
    Rails.logger.info(
      "YoutubeEmbeddableBackfillService: updated=#{updated} errors=#{errors} remaining_non_embeddable=#{remaining_count}"
    )
    {
      updated: updated,
      errors: errors,
      skipped_quota: false,
      remaining_non_embeddable: remaining_count
    }
  end

  def prioritized_video_ids
    slug_to_ids, all_ids = load_video_assets_index
    priority_ids = load_sequence_slugs.flat_map { |slug| slug_to_ids.fetch(slug, []) }
    (priority_ids + all_ids).uniq
  end

  private

  def load_sequence_slugs
    return [] unless File.file?(@sequence_manifest_path)

    data = JSON.parse(File.read(@sequence_manifest_path))
    episodes = data.fetch("episodes", [])
    episodes.sort_by { |ep| ep["number"].to_i }.filter_map { |ep| ep["slug"] }
  rescue StandardError => e
    Rails.logger.warn("YoutubeEmbeddableBackfillService: failed reading sequence manifest: #{e.message}")
    []
  end

  def load_video_assets_index
    return [{}, []] unless File.file?(@video_assets_path)

    raw = YAML.safe_load(File.read(@video_assets_path), permitted_classes: [Date, Time])
    assets = raw.is_a?(Hash) ? (raw["items"] || raw["assets"] || []) : Array(raw)

    slug_to_ids = Hash.new { |h, k| h[k] = [] }
    all_ids = []

    assets.each do |entry|
      next unless entry.is_a?(Hash)

      slug = (entry["id"] || entry["interview_id"] || entry["slug"]).to_s
      yt_ids = Array(entry["platforms"]).filter_map do |plat|
        next unless plat.is_a?(Hash) && plat["platform"].to_s == "youtube"

        embed_url = plat["embed_url"].to_s
        if embed_url =~ %r{youtube\.com/embed/([A-Za-z0-9_-]+)}
          Regexp.last_match(1)
        elsif plat["asset_id"].to_s != ""
          plat["asset_id"].to_s
        end
      end

      next if yt_ids.empty?

      slug_to_ids[slug].concat(yt_ids) unless slug.empty?
      all_ids.concat(yt_ids)
    end

    [slug_to_ids, all_ids.uniq]
  end

  def empty_result
    { updated: 0, errors: 0, skipped_quota: false, remaining_non_embeddable: 0 }
  end
end
