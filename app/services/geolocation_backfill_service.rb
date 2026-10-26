# frozen_string_literal: true

require "yaml"

class GeolocationBackfillService
  CANONICAL_LOCATIONS = {
    "scna" => { name: "Software Craftsmanship North America (Chicago, IL)", lat: 41.8687, lng: -87.6496, alt: 181.0 },
    "windycityrails" => { name: "WindyCityRails (Chicago, IL)", lat: 41.8827, lng: -87.6233, alt: 182.0 },
    "chicago-code-camp" => { name: "Chicago Code Camp (Glen Ellyn, IL)", lat: 41.8394, lng: -88.0833, alt: 228.0 },
    "that-conference" => { name: "That Conference (Wisconsin Dells, WI)", lat: 43.5938, lng: -89.7828, alt: 275.0 },
    "madison-ruby" => { name: "Madison Ruby (Madison, WI)", lat: 43.0731, lng: -89.4012, alt: 260.0 },
    "webvisions" => { name: "WebVisions (Chicago, IL)", lat: 41.8818, lng: -87.6232, alt: 182.0 },
    "pechakucha" => { name: "PechaKucha Chicago (Chicago, IL)", lat: 41.8322, lng: -87.6515, alt: 180.0 },
    "camp-tesomas" => { name: "Camp Tesomas (Rhinelander, WI)", lat: 45.6372, lng: -89.4121, alt: 480.0 },
    "phalanx-duel" => { name: "Phalanx Duel Camp Tesomas Genesis (Rhinelander, WI)", lat: 45.6372, lng: -89.4121, alt: 480.0 },
    "scmc" => { name: "Software Craftsmanship McHenry County (McHenry, IL)", lat: 42.3334, lng: -88.2762, alt: 242.0 }
  }.freeze

  VIDEO_ASSETS_PATH = "/Users/mike/github.com/just3ws/just3ws.github.io/_data/video_assets.yml"

  def self.backfill!
    new.backfill!
  end

  def backfill!
    assets_data = load_video_assets
    updated_count = 0

    MediaAsset.find_each do |asset|
      loc = resolve_location(asset, assets_data)
      next unless loc

      asset.update!(
        latitude: loc[:lat],
        longitude: loc[:lng],
        altitude: loc[:alt],
        recorded_at: loc[:recorded_at] || asset.recorded_at || asset.created_at,
        exif_metadata: (asset.exif_metadata || {}).merge({
          "location_name" => loc[:name],
          "source" => loc[:source],
          "backfilled_at" => Time.current.iso8601
        })
      )
      updated_count += 1
    end

    updated_count
  end

  private

  def load_video_assets
    return [] unless File.exist?(VIDEO_ASSETS_PATH)

    data = YAML.load_file(VIDEO_ASSETS_PATH)
    data["items"] || []
  rescue StandardError => e
    Rails.logger.warn("GeolocationBackfillService: Failed to parse video assets YAML: #{e.message}")
    []
  end

  def resolve_location(asset, assets_data)
    # 1. Match from video_assets.yml by video_id or title
    matched_entry = assets_data.find do |item|
      (asset.video_id.present? && item["id"] == asset.video_id) ||
        (asset.video_id.present? && (item["platforms"] || []).any? { |p| p["asset_id"] == asset.video_id }) ||
        (asset.title.present? && item["title"] == asset.title)
    end

    if matched_entry
      event = (matched_entry["event"] || matched_entry["conference_slug"] || "").downcase
      loc_key = CANONICAL_LOCATIONS.keys.find { |k| event.include?(k) }
      if loc_key
        loc = CANONICAL_LOCATIONS[loc_key]
        rec = parse_date(matched_entry["recorded_at"] || matched_entry["published_date"])
        return loc.merge(recorded_at: rec, source: "canonical_event_archive")
      end
    end

    # 2. Match by target series or keywords in title
    target_slug = asset.media_target&.slug.to_s
    title_lower = asset.title.to_s.downcase

    if target_slug == "phalanx-duel" || title_lower.include?("phalanx") || title_lower.include?("conrad")
      loc = CANONICAL_LOCATIONS["phalanx-duel"]
      return loc.merge(recorded_at: asset.recorded_at, source: "series_inference")
    end

    CANONICAL_LOCATIONS.each do |k, loc|
      if title_lower.include?(k) || (target_slug == "the-sound-above" && title_lower.include?("scna"))
        return loc.merge(recorded_at: asset.recorded_at, source: "keyword_inference")
      end
    end

    # 3. Default fallback for oral history community interviews: Chicago Software Craftsmanship
    if target_slug == "the-sound-above" || target_slug == "errata" || target_slug == "marginalia"
      loc = CANONICAL_LOCATIONS["scmc"]
      return loc.merge(recorded_at: asset.recorded_at, source: "default_community_hub")
    end

    nil
  end

  def parse_date(str)
    return nil if str.blank?

    Time.zone.parse(str.to_s)
  rescue StandardError
    nil
  end
end
