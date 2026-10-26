# frozen_string_literal: true

require "open3"
require "json"
require "time"

class VideoMetadataExtractor
  ISO_6709_REGEX = /\A([+-]\d+(?:\.\d+)?)([+-]\d+(?:\.\d+)?)(?:([+-]\d+(?:\.\d+)?))?/

  def self.extract(video_path)
    new(video_path).extract
  end

  def self.extract_hook_from_text(text)
    clean = text.to_s.gsub(/\s+/, " ").strip
    first_sentence = clean.split(/[.?!]/).first.to_s.strip
    return nil if first_sentence.empty?

    trimmed = first_sentence
    while trimmed =~ /^(hey|hello|hi|so|yeah|yes|alright|okay|today|we are|i am|i'm|just|um|uh|well)[,\s]+/i
      trimmed = trimmed.sub(/^(hey|hello|hi|so|yeah|yes|alright|okay|today|we are|i am|i'm|just|um|uh|well)[,\s]+/i, "").strip
    end

    words = trimmed.split
    summary = words.take(8).join(" ")
    summary = summary.gsub(/\b(?:ucastic|ugtastic)\b/i, "UGtastic")
    summary = summary.gsub(/\bblind\s+sight\b/i, "Blindsight")
    summary = summary.sub(/\s+is a book$/i, "")
    summary[0] = summary[0].upcase if summary[0]
    summary.presence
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
    return Time.parse(time_str) if time_str.present? rescue nil

    # Extract timestamp from canonical camera filename: VID_YYYYMMDD_HHMMSS
    if @video_path && (fn_match = File.basename(@video_path).match(/VID_(\d{4})(\d{2})(\d{2})_(\d{2})(\d{2})(\d{2})/))
      begin
        return Time.new(fn_match[1].to_i, fn_match[2].to_i, fn_match[3].to_i, fn_match[4].to_i, fn_match[5].to_i, fn_match[6].to_i)
      rescue ArgumentError
        nil
      end
    end

    File.exist?(@video_path) ? File.mtime(@video_path) : nil
  rescue StandardError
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
