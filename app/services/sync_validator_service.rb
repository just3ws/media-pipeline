# frozen_string_literal: true

class SyncValidatorService
  def self.validate_asset(asset, client: YoutubeClient.new)
    new(client: client).validate_asset(asset)
  end

  def self.validate_all(client: YoutubeClient.new)
    new(client: client).validate_all
  end

  def initialize(client: YoutubeClient.new)
    @client = client
  end

  def validate_asset(asset, yt_video: :unfetched)
    unless asset.video_id.present?
      asset.update!(
        sync_state: "local_only",
        sync_details: { "reason" => "No YouTube video ID associated" }
      )
      return { status: "local_only", diffs: [] }
    end

    yt_video = @client.get_video(asset.video_id) if yt_video == :unfetched
    unless yt_video
      asset.update!(
        sync_state: "remote_missing",
        sync_details: { "reason" => "Video #{asset.video_id} not found on YouTube" }
      )
      return { status: "remote_missing", diffs: ["Video not found on YouTube"] }
    end

    snippet = yt_video["snippet"] || {}
    status_info = yt_video["status"] || {}

    diffs = []
    diffs << "title_drift" if asset.title.present? && snippet["title"] != asset.title
    diffs << "description_drift" if asset.description.present? && snippet["description"] != asset.description
    diffs << "privacy_drift" if asset.privacy.present? && status_info["privacyStatus"] != asset.privacy

    state = diffs.empty? ? "in_sync" : "drift_detected"
    details = {
      "verified_at" => Time.current.iso8601,
      "diffs" => diffs,
      "youtube_title" => snippet["title"],
      "youtube_privacy" => status_info["privacyStatus"]
    }

    asset.update!(sync_state: state, sync_details: details)
    { status: state, diffs: diffs }
  rescue StandardError => e
    asset.update!(
      sync_state: "check_failed",
      sync_details: { "error" => e.message, "attempted_at" => Time.current.iso8601 }
    )
    { status: "check_failed", error: e.message }
  end

  def validate_all(limit: 50)
    results = { in_sync: 0, drift_detected: 0, local_only: 0, failed: 0 }
    assets = MediaAsset.where.not(video_id: nil).limit(limit).to_a
    remote_by_id = if assets.any? && @client.respond_to?(:get_videos)
      Array(@client.get_videos(assets.map(&:video_id))).index_by { |v| v["id"] }
    end

    assets.each do |asset|
      res = if remote_by_id
        validate_asset(asset, yt_video: remote_by_id[asset.video_id])
      else
        validate_asset(asset)
      end
      status_key = res[:status].to_sym
      results[status_key] = (results[status_key] || 0) + 1
    end
    results
  end
end
