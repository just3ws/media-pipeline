# frozen_string_literal: true

require "yaml"
require "json"

class LegacyMigrationService
  VIDEO_ASSETS_PATH = "/Users/mike/github.com/just3ws/just3ws.github.io/_data/video_assets.yml"
  INTAKE_BASE = File.expand_path("~/.local/var/media_intake/whoistechcmty")

  def self.run
    TargetSyncService.sync

    import_video_assets
    import_postgres_sources
    import_maildir_states
    unblock_completed_uploads
  end

  def self.import_video_assets
    return unless File.exist?(VIDEO_ASSETS_PATH)

    data = YAML.safe_load(File.read(VIDEO_ASSETS_PATH), permitted_classes: [Symbol]) || {}
    items = data["items"] || []

    default_target = MediaTarget.find_by(slug: "the-sound-above") || MediaTarget.first

    items.each do |item|
      yt_platform = (item["platforms"] || []).find { |p| p["platform"] == "youtube" }
      video_id = yt_platform ? yt_platform["video_id"] : nil

      if video_id.nil? && item["url"] =~ %r{(?:youtube\.com/watch\?v=|youtu\.be/)([\w-]+)}
        video_id = Regexp.last_match(1)
      end

      next unless video_id

      # Determine target based on category or series
      target = if item["event"].to_s =~ /errata|reading/i
                 MediaTarget.find_by(slug: "errata") || default_target
               elsif item["event"].to_s =~ /ramblin/i
                 MediaTarget.find_by(slug: "ramblin-amblin") || default_target
               elsif item["event"].to_s =~ /phalanx/i
                 MediaTarget.find_by(slug: "phalanx-duel") || default_target
               else
                 default_target
               end

      asset = MediaAsset.find_or_initialize_by(video_id: video_id)
      asset.assign_attributes(
        media_target: target,
        filename: "#{item['id'] || video_id}.mp4",
        title: item["title"].to_s.strip.slice(0, 100),
        description: item["description"].to_s.strip.slice(0, 5000),
        tags: item["tags"] || [],
        privacy: "public",
        youtube_playlist_id: target&.playlist_id,
        status: :processed
      )
      asset.save!
    end
  end

  def self.import_postgres_sources
    db_cmd = "psql -d my -t -A -F '|' -c \"SELECT source_id, title, ingest_status FROM media_sources WHERE source_type = 'youtube';\" 2>/dev/null"
    out = `#{db_cmd}`.strip
    return if out.empty?

    default_target = MediaTarget.find_by(slug: "the-sound-above") || MediaTarget.first

    out.lines.each do |line|
      parts = line.strip.split("|")
      next unless parts.size >= 3

      vid, title, status = parts
      asset = MediaAsset.find_or_initialize_by(video_id: vid)
      asset.assign_attributes(
        media_target: asset.media_target || default_target,
        filename: asset.filename || "#{vid}.mp4",
        title: (asset.title.presence || title).to_s.strip.slice(0, 100),
        status: status == "done" ? :processed : :pending,
        privacy: asset.privacy || "public"
      )
      asset.save!
    end
  end

  def self.import_maildir_states
    MediaTarget.find_each do |target|
      target_dir = File.join(INTAKE_BASE, target.slug)
      next unless Dir.exist?(target_dir)

      # 1. Blocked items
      Dir.glob(File.join(target_dir, "blocked", "*.mp4")).each do |mp4|
        filename = File.basename(mp4)
        asset = MediaAsset.find_or_initialize_by(media_target: target, filename: filename)
        state_file = "#{mp4}.state.json"
        video_id = nil
        if File.exist?(state_file)
          state = JSON.parse(File.read(state_file)) rescue {}
          video_id = state.dig("substates", "youtube_upload", "video_id")
        end

        asset.assign_attributes(
          file_path: mp4,
          file_size_bytes: File.size(mp4),
          status: :blocked,
          video_id: video_id,
          error_message: "Blocked in Maildir queue awaiting unblocking"
        )
        asset.save!
      end

      # 2. Processed receipts
      Dir.glob(File.join(target_dir, "processed", "**", "*.receipt.json")).each do |rcpt|
        data = JSON.parse(File.read(rcpt)) rescue {}
        vid = data["video_id"]
        next unless vid

        filename = File.basename(rcpt, ".mp4.receipt.json") + ".mp4"
        asset = MediaAsset.find_or_initialize_by(video_id: vid)
        asset.assign_attributes(
          media_target: target,
          filename: filename,
          title: data["title"] || asset.title || filename,
          status: :processed,
          youtube_playlist_id: target.playlist_id
        )
        asset.save!
      end
    end
  end

  def self.unblock_completed_uploads
    client = YoutubeClient.new
    return unless client.authenticated?

    MediaAsset.where(status: :blocked).where.not(video_id: nil).find_each do |asset|
      target = asset.media_target
      next unless target&.playlist_id.present?

      # Assign to playlist now that quota has reset
      begin
        client.add_playlist_item(target.playlist_id, asset.video_id)
        asset.update!(
          youtube_playlist_id: target.playlist_id,
          status: :processed,
          error_message: nil
        )
      rescue StandardError => e
        Rails.logger.warn("Unblock playlist assignment deferred: #{e.message}")
      end
    end
  end
end
