# frozen_string_literal: true

# Retires superseded YouTube videos to unlisted with a canonical pointer block
# in the description, optional category prefix ([Legacy], [Archived], [Rough Cut]),
# and playlist cleanup so external links remain valid without polluting public feeds.
class CanonicalSupersedeService
  REASONS = MediaAsset::SUPERSEDED_REASONS
  PREFIX_STRIP_PATTERN = /\A(?:\[(?:Legacy|Archived|Rough Cut)\]\s*)+/i
  REDIRECT_START = "Canonical version:"
  REDIRECT_DIVIDER = "\n\n---\n\n"
  REDIRECT_BLOCK_PATTERN = /\ACanonical version: https:\/\/www\.youtube\.com\/watch\?v=[^\n]+\n(?:\([^\n]*\)\n)?\n---\n\n/m

  def self.supersede!(legacy_asset:, canonical_asset:, reason: "legacy", prefix_title: true,
                      remove_from_playlist: true, archive_playlist_id: nil, client: YoutubeClient.new)
    new(client: client).supersede!(
      legacy_asset: legacy_asset,
      canonical_asset: canonical_asset,
      reason: reason,
      prefix_title: prefix_title,
      remove_from_playlist: remove_from_playlist,
      archive_playlist_id: archive_playlist_id
    )
  end

  def self.supersede_video!(legacy_video_id:, canonical_asset:, reason: "archived", prefix_title: true,
                            remove_from_playlist: true, archive_playlist_id: nil, client: YoutubeClient.new)
    new(client: client).supersede_video!(
      legacy_video_id: legacy_video_id,
      canonical_asset: canonical_asset,
      reason: reason,
      prefix_title: prefix_title,
      remove_from_playlist: remove_from_playlist,
      archive_playlist_id: archive_playlist_id
    )
  end

  def self.series_summary(target_slug)
    target = MediaTarget.find_by!(slug: target_slug.to_s)
    assets = target.media_assets.where.not(video_id: [nil, ""]).order(:id)
    canonical = assets.select { |a| !a.superseded? && a.privacy == "public" }
    superseded = assets.select(&:superseded?)
    unlisted_other = assets.select { |a| !a.superseded? && a.privacy == "unlisted" }
    private_other = assets.select { |a| !a.superseded? && a.privacy == "private" }

    {
      target: target.slug,
      series_name: target.series_name,
      playlist_id: target.playlist_id,
      canonical_count: canonical.size,
      superseded_count: superseded.size,
      unlisted_unlinked_count: unlisted_other.size,
      private_unlinked_count: private_other.size,
      canonical: canonical,
      superseded: superseded,
      unlisted_other: unlisted_other,
      private_other: private_other
    }
  end

  def self.canonize_series!(target_slug)
    target = MediaTarget.find_by!(slug: target_slug.to_s)
    assigned = 0
    target.media_assets.where.not(video_id: [nil, ""]).where(privacy: "public", superseded_by_id: nil).order(:id).each do |asset|
      next if asset.canonical_slot.present?

      slug_part = asset.title.to_s.parameterize[0, 60].presence || "asset-#{asset.id}"
      asset.update!(canonical_slot: "#{target.slug}/#{slug_part}")
      assigned += 1
    end
    assigned
  end

  def initialize(client: YoutubeClient.new)
    @client = client
  end

  def supersede!(legacy_asset:, canonical_asset:, reason: "legacy", prefix_title: true,
                 remove_from_playlist: true, archive_playlist_id: nil)
    validate_reason!(reason)
    raise ArgumentError, "Legacy and canonical assets must be distinct." if legacy_asset.id == canonical_asset.id
    raise ArgumentError, "Legacy asset ##{legacy_asset.id} has no YouTube video_id." if legacy_asset.video_id.blank?

    canonical_head = canonical_asset.canonical_head
    raise ArgumentError, "Canonical asset ##{canonical_head.id} has no YouTube video_id." if canonical_head.video_id.blank?
    raise ArgumentError, "Cannot create a supersede cycle." if canonical_head.id == legacy_asset.id

    slot = canonical_head.canonical_slot.presence || legacy_asset.canonical_slot.presence
    if slot.present? && canonical_head.canonical_slot.blank?
      canonical_head.update!(canonical_slot: slot)
    end

    updated_title = build_legacy_title(legacy_asset.title.to_s, reason: reason, prefix_title: prefix_title)
    updated_desc = prepend_canonical_pointer(legacy_asset.description.to_s, canonical_head)
    cat_id = legacy_asset.media_target&.category_id.presence || "28"
    tags = Array(legacy_asset.tags)

    @client.update_video(legacy_asset.video_id, {
      snippet: {
        title: updated_title,
        description: updated_desc,
        tags: tags,
        categoryId: cat_id
      },
      status: {
        privacyStatus: "unlisted",
        selfDeclaredMadeForKids: false
      }
    })

    primary_pl = legacy_asset.youtube_playlist_id.presence || legacy_asset.media_target&.playlist_id
    remove_from_youtube_playlist(primary_pl, legacy_asset.video_id) if remove_from_playlist && primary_pl.present?
    add_to_youtube_playlist(archive_playlist_id, legacy_asset.video_id) if archive_playlist_id.present?

    legacy_asset.update!(
      superseded_by: canonical_head,
      superseded_reason: reason.to_s,
      canonical_slot: slot,
      privacy: "unlisted",
      title: updated_title,
      description: updated_desc
    )

    legacy_asset.record_event!("superseded_by_canonical", details: {
      "canonical_asset_id" => canonical_head.id,
      "canonical_video_id" => canonical_head.video_id,
      "reason" => reason.to_s,
      "privacy" => "unlisted"
    })

    update_cached_youtube_video(legacy_asset.video_id, title: updated_title, description: updated_desc, privacy: "unlisted")
    legacy_asset
  end

  def supersede_video!(legacy_video_id:, canonical_asset:, reason: "archived", prefix_title: true,
                       remove_from_playlist: true, archive_playlist_id: nil)
    validate_reason!(reason)
    canonical_head = canonical_asset.canonical_head
    raise ArgumentError, "Canonical asset ##{canonical_head.id} has no YouTube video_id." if canonical_head.video_id.blank?
    raise ArgumentError, "Legacy and canonical video_id must differ." if legacy_video_id.to_s == canonical_head.video_id

    remote = @client.get_video(legacy_video_id)
    raise ArgumentError, "YouTube video #{legacy_video_id} not found." unless remote

    snippet = remote["snippet"] || {}
    updated_title = build_legacy_title(snippet["title"].to_s, reason: reason, prefix_title: prefix_title)
    updated_desc = prepend_canonical_pointer(snippet["description"].to_s, canonical_head)

    @client.update_video(legacy_video_id, {
      snippet: {
        title: updated_title,
        description: updated_desc,
        tags: Array(snippet["tags"]),
        categoryId: snippet["categoryId"].presence || canonical_head.media_target&.category_id.presence || "28"
      },
      status: {
        privacyStatus: "unlisted",
        selfDeclaredMadeForKids: false
      }
    })

    primary_pl = canonical_head.youtube_playlist_id.presence || canonical_head.media_target&.playlist_id
    remove_from_youtube_playlist(primary_pl, legacy_video_id) if remove_from_playlist && primary_pl.present?
    add_to_youtube_playlist(archive_playlist_id, legacy_video_id) if archive_playlist_id.present?

    update_cached_youtube_video(legacy_video_id, title: updated_title, description: updated_desc, privacy: "unlisted")
    legacy_video_id
  end

  private

  def validate_reason!(reason)
    return if REASONS.key?(reason.to_s)

    raise ArgumentError, "Invalid supersede reason '#{reason}'. Expected one of: #{REASONS.keys.join(', ')}"
  end

  def build_legacy_title(title, reason:, prefix_title:)
    clean = title.to_s.sub(PREFIX_STRIP_PATTERN, "").strip
    return clean[0, 100] unless prefix_title

    prefix = "#{REASONS.fetch(reason.to_s)} "
    max_body = 100 - prefix.length
    "#{prefix}#{clean[0, max_body].rstrip}"
  end

  def prepend_canonical_pointer(description, canonical_asset)
    body = description.to_s.sub(REDIRECT_BLOCK_PATTERN, "")
    canonical_title = canonical_asset.title.to_s.strip
    header = "#{REDIRECT_START} https://www.youtube.com/watch?v=#{canonical_asset.video_id}\n"
    header += "(#{canonical_title})\n" if canonical_title.present?
    header += "\n---\n\n"
    "#{header}#{body}"[0, 5000]
  end

  def remove_from_youtube_playlist(playlist_id, video_id)
    item_id = @client.find_playlist_item_id(playlist_id, video_id)
    @client.delete_playlist_item(item_id) if item_id.present?
  end

  def add_to_youtube_playlist(playlist_id, video_id)
    return if @client.playlist_contains_video?(playlist_id, video_id)

    @client.add_playlist_item(playlist_id, video_id)
  end

  def update_cached_youtube_video(video_id, title:, description:, privacy:)
    yv = YoutubeVideo.find_by(video_id: video_id)
    return unless yv

    yv.update!(title: title, description: description, privacy_status: privacy, synced_at: Time.current)
  end
end
