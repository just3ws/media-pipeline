# frozen_string_literal: true

require "open3"
require "json"
require "time"

class VideoMetadataExtractor
  ISO_6709_REGEX = /\A([+-]\d+(?:\.\d+)?)([+-]\d+(?:\.\d+)?)(?:([+-]\d+(?:\.\d+)?))?/

  def self.extract(video_path)
    new(video_path).extract
  end

  def initialize(video_path)
    @video_path = video_path
  end

  def extract
    return empty_metadata unless @video_path && File.exist?(@video_path)

    cmd = [
      "ffprobe",
      "-v", "quiet",
      "-print_format", "json",
      "-show_format",
      "-show_streams",
      @video_path
    ]

    stdout, stderr, status = Open3.capture3(*cmd)
    return empty_metadata unless status.success?

    data = JSON.parse(stdout)
    format = data["format"] || {}
    tags = format["tags"] || {}

    # Extract location if available
    location_str = tags["location"] ||
                   tags["location-eng"] ||
                   tags["com.apple.quicktime.location.ISO6709"]

    geo = parse_location(location_str)

    # Extract recorded time
    creation_time = tags["creation_time"]
    recorded_at = parse_time(creation_time)

    duration = format["duration"].to_f

    {
      latitude: geo[:latitude],
      longitude: geo[:longitude],
      altitude: geo[:altitude],
      recorded_at: recorded_at,
      duration_seconds: duration.positive? ? duration : nil,
      exif_metadata: {
        "format_name" => format["format_name"],
        "bit_rate" => format["bit_rate"],
        "encoder" => tags["encoder"],
        "model" => tags["model"] || tags["make"],
        "location_raw" => location_str,
        "creation_time_raw" => creation_time
      }.compact
    }
  rescue StandardError => e
    Rails.logger.warn("VideoMetadataExtractor error on #{@video_path}: #{e.message}")
    empty_metadata
  end

  private

  def parse_location(str)
    return { latitude: nil, longitude: nil, altitude: nil } if str.blank?

    clean_str = str.to_s.strip
    match = clean_str.match(ISO_6709_REGEX)
    return { latitude: nil, longitude: nil, altitude: nil } unless match

    {
      latitude: match[1] ? match[1].to_f : nil,
      longitude: match[2] ? match[2].to_f : nil,
      altitude: match[3] ? match[3].to_f : nil
    }
  end

  def parse_time(time_str)
    return nil if time_str.blank?

    Time.parse(time_str)
  rescue ArgumentError
    nil
  end

  def empty_metadata
    {
      latitude: nil,
      longitude: nil,
      altitude: nil,
      recorded_at: nil,
      duration_seconds: nil,
      exif_metadata: {}
    }
  end
end
