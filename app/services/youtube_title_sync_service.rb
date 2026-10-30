# frozen_string_literal: true

class YoutubeTitleSyncService
  SNIPPET_FIELDS = %w[title description tags categoryId defaultLanguage defaultAudioLanguage].freeze

  def sync!(asset, client:, remote_video: nil, source:)
    asset.reload
    return :no_video_id if asset.video_id.blank?
    return :review_required if asset.sidecar_data.to_h.dig("title_review", "status") == "review_required"
    return :missing_title if asset.title.blank? || asset.title.length > 100

    remote_video = client.get_video(asset.video_id) if remote_video.blank? || remote_video["snippet"].blank?
    return :remote_missing unless remote_video

    remote_title = remote_video.dig("snippet", "title")
    return :already_in_sync if remote_title == asset.title

    snippet = remote_video.fetch("snippet", {}).slice(*SNIPPET_FIELDS)
    snippet["title"] = asset.title
    client.update_video(asset.video_id, { "snippet" => snippet })
    asset.reload
    raise "Local title changed repeatedly during YouTube title synchronization" if asset.title != snippet["title"]
    asset.record_event!("youtube_title_synced", details: {
      "source" => source,
      "previous_title" => remote_title,
      "title" => asset.title
    })
    :updated
  end
end
