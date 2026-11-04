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

    remote_snippet = remote_video.fetch("snippet", {})
    remote_title = remote_snippet["title"]
    desired_audio_language = asset.media_target&.default_audio_language.presence
    title_changed = remote_title != asset.title
    language_changed = desired_audio_language.present? && remote_snippet["defaultAudioLanguage"] != desired_audio_language
    return :already_in_sync unless title_changed || language_changed

    snippet = remote_snippet.slice(*SNIPPET_FIELDS)
    snippet["title"] = asset.title
    snippet["defaultAudioLanguage"] = desired_audio_language if desired_audio_language.present?
    client.update_video(asset.video_id, { "snippet" => snippet })
    asset.reload
    raise "Local title changed repeatedly during YouTube title synchronization" if asset.title != snippet["title"]
    if title_changed
      asset.record_event!("youtube_title_synced", details: {
        "source" => source,
        "previous_title" => remote_title,
        "title" => asset.title
      })
    end
    if language_changed
      asset.record_event!("youtube_language_synced", details: {
        "source" => source,
        "field" => "defaultAudioLanguage",
        "previous_language" => remote_snippet["defaultAudioLanguage"],
        "language" => desired_audio_language
      })
    end
    :updated
  end
end
