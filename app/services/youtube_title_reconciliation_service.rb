# frozen_string_literal: true

class YoutubeTitleReconciliationService
  def call(target:, apply: false, client: YoutubeClient.new)
    assets = MediaAsset.where(media_target_id: target.id).where.not(video_id: [nil, ""]).order(:id).to_a
    eligible = assets.reject do |asset|
      asset.publishing? || asset.uploaded? || asset.sidecar_data.to_h.dig("title_review", "status") == "review_required"
    end
    videos = {}
    eligible.map(&:video_id).uniq.each_slice(50) do |batch|
      Array(client.get_videos(batch)).each { |video| videos[video["id"]] = video }
    end

    rows = assets.map do |asset|
      review = asset.sidecar_data.to_h.dig("title_review", "status") == "review_required"
      in_flight = asset.publishing? || asset.uploaded?
      video = videos[asset.video_id]
      status = if review
                 "skipped_review_required"
      elsif in_flight
                 "skipped_in_flight"
      elsif asset.title.blank? || asset.title.length > 100
                 "invalid_local_title"
      elsif video.nil?
                 "remote_missing"
      elsif video.dig("snippet", "title") == asset.title
                 "in_sync"
      else
                 "title_drift"
      end
      { asset_id: asset.id, video_id: asset.video_id, local_title: asset.title,
        remote_title: video&.dig("snippet", "title"), status: status, _asset: asset, _video: video }
    end

    changes = rows.select { |row| row[:status] == "title_drift" }
    if apply && changes.any?
      cost = PipelineConfigService.quota_costs["video_update"].to_i * changes.size
      raise "Insufficient YouTube quota for #{changes.size} title updates (#{cost} units required). No titles were changed." unless YoutubeQuotaService.can_afford?(cost)

      changes.each do |row|
        begin
          row[:status] = YoutubeTitleSyncService.new.sync!(row[:_asset].reload, client: client,
            remote_video: row[:_video], source: "operator_reconcile").to_s
        rescue StandardError => e
          row[:status] = "update_error"
          row[:error] = "#{e.class}: #{e.message}"
        end
      end
    end

    rows.each { |row| row.delete(:_asset); row.delete(:_video) }
    { target: target.slug, apply: apply, checked: eligible.size, title_drift: changes.size, assets: rows }
  end
end
