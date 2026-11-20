# frozen_string_literal: true

require "digest"
require "json"
require "open3"

class MediaDuplicateEvidenceService
  LEVELS = %w[catalog stored filesystem media hash].freeze
  WEIGHT_MODEL_VERSION = "1.1".freeze
  HIGH_CONFIDENCE_THRESHOLD = 80
  CONFIDENCE_BANDS = { low: 0, possible: 40, strong: 65, high: HIGH_CONFIDENCE_THRESHOLD }.freeze
  EXIFTOOL_FIELDS = %w[
    -FileType -FileSize# -ImageWidth -ImageHeight -VideoFrameRate -CompressorID
    -AudioFormat -AudioSampleRate -AudioChannels -CreateDate -MediaCreateDate
    -TrackCreateDate -Make -Model -Software
  ].freeze
  FFPROBE_FIELDS = "format=format_name,duration,size,bit_rate:format_tags=creation_time,encoder:" \
    "stream=index,codec_type,codec_name,width,height,pix_fmt,r_frame_rate,avg_frame_rate," \
    "sample_rate,channels,channel_layout,duration,bit_rate:stream_tags=creation_time,handler_name".freeze

  def call(level: "catalog", asset_ids: nil, target_slug: nil, max_bytes: nil, force_hash: false)
    raise ArgumentError, "level must be one of: #{LEVELS.join(", ")}" unless LEVELS.include?(level)

    selected_ids = Array(asset_ids).map(&:to_i).uniq
    validate_hash_request!(level, selected_ids, max_bytes, force_hash)

    assets = MediaAsset.includes(:media_target).where.not(status: "canceled").order(:id)
    assets = assets.joins(:media_target).where(media_targets: { slug: target_slug }) if target_slug.present?
    assets = assets.to_a
    raise ArgumentError, "No assets matched the requested scope." if assets.empty?

    selected = selected_ids.map do |id|
      assets.find { |asset| asset.id == id } || raise(ArgumentError, "Asset ##{id} is outside the requested scope or does not exist.")
    end

    pairs = if selected.size == 2
              [selected]
    elsif selected.size == 1
              candidate_pairs(assets).select { |pair| pair.any? { |asset| asset.id == selected.first.id } }
    else
              candidate_pairs(assets)
    end

    reports = pairs.map { |pair| compare_pair(pair, level:, max_bytes:, force_hash:) }
    {
      schema_version: 1,
      checked_at: Time.current.utc.iso8601,
      read_only: true,
      side_effects: [],
      level: level,
      weight_model_version: WEIGHT_MODEL_VERSION,
      high_confidence_threshold: HIGH_CONFIDENCE_THRESHOLD,
      scope: { target: target_slug, asset_ids: selected_ids.presence },
      candidate_count: reports.size,
      candidates: reports
    }
  end

  private

  def validate_hash_request!(level, asset_ids, max_bytes, force_hash)
    if force_hash && level != "hash"
      raise ArgumentError, "--force-hash is valid only with --level hash."
    end
    return unless level == "hash"

    raise ArgumentError, "Hash comparison requires exactly two --ids." unless asset_ids.size == 2
    raise ArgumentError, "Hash comparison requires --max-bytes as an explicit read budget." unless max_bytes.to_i.positive?
  end

  def candidate_pairs(assets)
    pairs = {}
    assets.group_by { |asset| MediaContentIdentityService.canonical_filename(asset.filename).downcase }.each_value do |group|
      group.combination(2) { |pair| pairs[pair.map(&:id).sort] = pair }
    end
    assets.select { |asset| asset.content_sha256.present? }.group_by(&:content_sha256).each_value do |group|
      group.combination(2) { |pair| pairs[pair.map(&:id).sort] = pair }
    end
    pairs.values.sort_by { |pair| pair.map(&:id).sort }
  end

  def compare_pair(pair, level:, max_bytes:, force_hash:)
    left, right = pair.sort_by(&:id)
    left_catalog = catalog_evidence(left)
    right_catalog = catalog_evidence(right)
    evidence = {
      normalized_filename_match: left_catalog[:normalized_filename] == right_catalog[:normalized_filename],
      recorded_size_match: left_catalog[:recorded_size_bytes] == right_catalog[:recorded_size_bytes],
      target_match: left_catalog[:target] == right_catalog[:target],
      duplicate_link_between_pair: left.duplicate_of_id == right.id || right.duplicate_of_id == left.id,
      stored_hash_match: if left.content_sha256.present? && right.content_sha256.present?
                           left.content_sha256 == right.content_sha256
                         end
    }
    evidence.merge!(prior_media_review_evidence(left, right))

    result = {
      assets: [left_catalog, right_catalog],
      evidence: evidence,
      assessment: nil,
      score: score_result(left, right, evidence)
    }
    result[:assessment] = result[:score][:decision]

    return result if level == "catalog"

    merge_stored_media_evidence!(result, left, right)
    result[:score] = score_result(left, right, result[:evidence])
    return result if level == "stored"

    left_file = filesystem_evidence(left)
    right_file = filesystem_evidence(right)
    result[:filesystem] = [left_file, right_file]
    result[:evidence].merge!(
      resident_size_match: both_local?(left_file, right_file) ? left_file[:actual_size_bytes] == right_file[:actual_size_bytes] : nil,
      modification_time_match: both_local?(left_file, right_file) ? left_file[:modified_at] == right_file[:modified_at] : nil
    )
    result[:evidence][:actual_size_match] = if left_file[:actual_size_bytes] && right_file[:actual_size_bytes]
                                              left_file[:actual_size_bytes] == right_file[:actual_size_bytes]
    end
    result[:evidence][:modification_time_close] = close_file_times?(left_file[:modified_at], right_file[:modified_at])
    prior_review_fresh = prior_media_review_fresh?(result[:evidence][:prior_media_review_at], left_file[:modified_at], right_file[:modified_at])
    result[:evidence][:prior_media_review_fresh] = prior_review_fresh
    result[:evidence][:prior_media_stream_match] = true if prior_review_fresh && result[:evidence][:prior_media_stream_recorded]
    result[:evidence][:prior_media_exif_match] = true if prior_review_fresh && result[:evidence][:prior_media_exif_recorded]
    result[:score] = score_result(left, right, result[:evidence])
    result[:assessment] = result[:score][:decision]
    return result if level == "filesystem"

    if level == "media" && result[:score][:confidence] == "high"
      result[:gated] = { next_tier: "media", reason: "high_confidence_threshold_met", media_metadata_skipped: true }
      return result
    end

    if level == "hash" && result[:score][:confidence] == "high" && !force_hash
      result[:gated] = { next_tier: "hash", reason: "high_confidence_threshold_met", hash_skipped: true }
      result[:assessment] = "high_confidence_same_media_hash_skipped"
      return result
    end

    if both_local?(left_file, right_file)
      left_media = media_evidence(left.file_path)
      right_media = media_evidence(right.file_path)
      result[:media] = [left_media, right_media]
      result[:evidence][:ffprobe_match] = left_media[:ffprobe].present? && left_media[:ffprobe] == right_media[:ffprobe]
      if left_media[:exiftool].present? && right_media[:exiftool].present?
        result[:evidence][:exiftool_match] = left_media[:exiftool] == right_media[:exiftool]
      else
        result[:evidence][:exiftool_match] = nil
      end
      result[:evidence][:ffprobe_stream_match] = ffprobe_streams_match?(left_media[:ffprobe], right_media[:ffprobe])
      result[:evidence][:ffprobe_duration_match] = ffprobe_duration_match?(left_media[:ffprobe], right_media[:ffprobe])
      result[:score] = score_result(left, right, result[:evidence])
      result[:assessment] = result[:score][:decision]
    else
      result[:media] = [{ skipped: "source_not_local" }, { skipped: "source_not_local" }]
      result[:gated] = { next_tier: "media", reason: "source_not_local_no_hydration_attempted", media_metadata_skipped: true }
      result[:assessment] = result[:score][:decision]
    end
    return result if level == "media"

    if result[:score][:confidence] == "high" && !force_hash
      result[:gated] = { next_tier: "hash", reason: "high_confidence_threshold_met", hash_skipped: true }
      result[:assessment] = "high_confidence_same_media_hash_skipped"
      return result
    end

    if left.file_size_bytes.to_i != right.file_size_bytes.to_i
      result[:gated] = { next_tier: "hash", reason: "recorded_sizes_differ_byte_identity_impossible", hash_skipped: true }
      result[:byte_identity] = "different_sizes"
      result[:assessment] = "different_file_sizes_hash_skipped"
      return result
    end

    unless both_local?(left_file, right_file)
      result[:gated] = { next_tier: "hash", reason: "source_not_local_no_hydration_attempted", hash_skipped: true }
      result[:assessment] = "hash_skipped_source_not_local"
      return result
    end

    expected_bytes = left_file[:actual_size_bytes].to_i + right_file[:actual_size_bytes].to_i
    raise ArgumentError, "Two-file read estimate #{expected_bytes} exceeds --max-bytes #{max_bytes}." if expected_bytes > max_bytes.to_i
    raise ArgumentError, "Hash comparison refuses a source with a size mismatch." unless result[:evidence][:resident_size_match]

    left_hash = sha256_if_unchanged(left, left_file)
    right_hash = sha256_if_unchanged(right, right_file)
    result[:hashes] = [left_hash, right_hash].map { |hash| { algorithm: "SHA-256", value: hash } }
    result[:evidence][:sha256_match] = left_hash == right_hash
    result[:score] = score_result(left, right, result[:evidence])
    result[:assessment] = left_hash == right_hash ? "hash_confirmed_same_content" : "hash_confirmed_different_content"
    result[:byte_identity] = left_hash == right_hash ? "confirmed_same" : "confirmed_different"
    result[:bytes_read_estimate] = expected_bytes
    result
  end

  def prior_media_review_evidence(left, right)
    events = MediaAssetEvent.where(media_asset_id: [left.id, right.id], event_type: %w[duplicate_metadata_review duplicate_exif_review])
                            .order(created_at: :desc).limit(20)
    details = events.filter_map do |event|
      data = event.details.to_h.stringify_keys
      pair_ids = [data["canonical_asset_id"].to_i, data["candidate_asset_id"].to_i].sort
      next unless pair_ids == [left.id, right.id].sort
      next unless data["byte_hash_verified"] == false

      [event, data]
    end
    metadata = details.find { |event, _data| event.event_type == "duplicate_metadata_review" }&.last || {}
    exif = details.find { |event, _data| event.event_type == "duplicate_exif_review" }&.last || {}
    recorded_fields = Array(metadata["evidence"])
    exif_fields = Array(exif["whitelisted_metadata_match"])
    stream_match = recorded_fields.include?("equal_video_streams") && recorded_fields.include?("equal_audio_streams")
    exif_match = %w[dimensions frame_rate video_codec audio_codec audio_sample_rate audio_channels container_creation_time].all? do |field|
      exif_fields.include?(field)
    end

    {
      prior_media_stream_recorded: stream_match ? true : nil,
      prior_media_exif_recorded: exif_match ? true : nil,
      prior_media_review_at: details.first&.first&.created_at&.utc&.iso8601
    }
  end

  def catalog_evidence(asset)
    {
      id: asset.id,
      filename: asset.filename,
      normalized_filename: MediaContentIdentityService.canonical_filename(asset.filename).downcase,
      target: asset.media_target&.slug,
      status: asset.status,
      recorded_size_bytes: asset.file_size_bytes,
      created_at: asset.created_at&.utc&.iso8601,
      youtube_video_present: asset.video_id.present?,
      duplicate_of_id: asset.duplicate_of_id,
      stored_fingerprint_present: asset.content_sha256.present?
    }
  end

  def merge_stored_media_evidence!(result, left, right)
    left_exif = safe_stored_metadata(left)
    right_exif = safe_stored_metadata(right)
    duration_delta = if left.duration_seconds.present? && right.duration_seconds.present?
                       (left.duration_seconds.to_f - right.duration_seconds.to_f).abs
    end
    recorded_delta = if left.recorded_at.present? && right.recorded_at.present?
                       (left.recorded_at - right.recorded_at).abs
    end

    result[:stored_media] = {
      duration_seconds: [left.duration_seconds, right.duration_seconds],
      recorded_at: [left.recorded_at&.utc&.iso8601, right.recorded_at&.utc&.iso8601],
      safe_metadata_fields_present: [left_exif.keys.sort, right_exif.keys.sort]
    }
    result[:evidence].merge!(
      stored_duration_match: duration_delta && duration_delta <= 0.25,
      stored_recorded_time_match: recorded_delta && recorded_delta <= 2,
      stored_format_match: field_match(left_exif, right_exif, "format_name"),
      stored_encoder_match: field_match(left_exif, right_exif, "encoder"),
      stored_model_match: field_match(left_exif, right_exif, "model"),
      stored_bitrate_match: numeric_match(left_exif["bit_rate"], right_exif["bit_rate"], tolerance: 0.01)
    )
  end

  def safe_stored_metadata(asset)
    asset.exif_metadata.to_h.stringify_keys.slice("format_name", "bit_rate", "encoder", "model")
  end

  def field_match(left, right, key)
    return nil if left[key].blank? || right[key].blank?

    left[key].to_s == right[key].to_s
  end

  def numeric_match(left, right, tolerance:)
    return nil if left.blank? || right.blank?

    left_value = Float(left)
    right_value = Float(right)
    scale = [left_value.abs, right_value.abs, 1.0].max
    (left_value - right_value).abs / scale <= tolerance
  rescue ArgumentError, TypeError
    nil
  end

  def score_result(left, right, evidence)
    details = []
    add = lambda do |tier, key, weight, value, negative_weight: 0|
      if value == true
        details << { tier: tier, clue: key, points: weight, result: "match" }
      elsif value == false && negative_weight.positive?
        details << { tier: tier, clue: key, points: -negative_weight, result: "conflict" }
      end
    end

    add.call("catalog", "normalized_filename_match", 12, evidence[:normalized_filename_match])
    add.call("catalog", "recorded_size_match", 18, evidence[:recorded_size_match], negative_weight: 20)
    add.call("catalog", "target_match", 2, evidence[:target_match])
    catalog_date_match = timestamp_close?(left.created_at, right.created_at, seconds: 600)
    add.call("catalog", "catalog_created_within_10m", 3, catalog_date_match)
    add.call("stored_media", "stored_duration_within_250ms", 12, evidence[:stored_duration_match], negative_weight: 12)
    add.call("stored_media", "stored_recorded_time_within_2s", 10, evidence[:stored_recorded_time_match], negative_weight: 10)
    add.call("stored_media", "stored_format_match", 3, evidence[:stored_format_match])
    add.call("stored_media", "stored_encoder_match", 2, evidence[:stored_encoder_match])
    add.call("stored_media", "stored_model_match", 2, evidence[:stored_model_match])
    add.call("stored_media", "stored_bitrate_within_1pct", 2, evidence[:stored_bitrate_match])
    add.call("filesystem", "actual_size_match", 15, evidence[:actual_size_match], negative_weight: 20)
    add.call("filesystem", "filesystem_mtime_within_2s", 2, evidence[:modification_time_close])
    add.call("live_media", "ffprobe_stream_layout_match", 10, evidence[:ffprobe_stream_match], negative_weight: 20)
    add.call("live_media", "ffprobe_duration_match", 8, evidence[:ffprobe_duration_match], negative_weight: 12)
    add.call("live_media", "whitelisted_exiftool_match", 5, evidence[:exiftool_match])
    add.call("prior_review", "previous_ffprobe_stream_match", 10, evidence[:prior_media_stream_match])
    add.call("prior_review", "previous_whitelisted_exif_match", 5, evidence[:prior_media_exif_match])
    details << { tier: "hash", clue: "stored_sha256_match", points: 100, result: "match" } if evidence[:stored_hash_match] == true
    details << { tier: "hash", clue: "stored_sha256_mismatch", points: -100, result: "conflict" } if evidence[:stored_hash_match] == false
    details << { tier: "hash", clue: "sha256_match", points: 100, result: "match" } if evidence[:sha256_match] == true
    details << { tier: "hash", clue: "sha256_mismatch", points: -100, result: "conflict" } if evidence[:sha256_match] == false

    raw_score = details.sum { |detail| detail[:points] }
    score = raw_score.clamp(0, 100)
    confidence = if score >= CONFIDENCE_BANDS[:high]
                   "high"
    elsif score >= CONFIDENCE_BANDS[:strong]
                   "strong"
    elsif score >= CONFIDENCE_BANDS[:possible]
                   "possible"
    else
                   "low"
    end
    decision = if evidence[:sha256_match] == true || evidence[:stored_hash_match] == true
                 "hash_confirmed_same_content"
    elsif evidence[:sha256_match] == false || evidence[:stored_hash_match] == false
                 "hash_confirmed_different_content"
    else
      case confidence
      when "high" then "high_confidence_same_media_candidate"
      when "strong" then "strong_same_media_candidate"
      when "possible" then "possible_same_media_candidate"
      else "weak_or_conflicting_candidate"
      end
    end
    byte_identity = if evidence[:sha256_match] == true
                      "confirmed_same"
    elsif evidence[:stored_hash_match] == true
                      "confirmed_same"
    elsif evidence[:sha256_match] == false || evidence[:recorded_size_match] == false
                      "not_same_bytes"
    elsif evidence[:stored_hash_match] == false
                      "not_same_bytes"
    else
                      "unverified"
    end

    points_by_tier = details.group_by { |detail| detail[:tier] }.transform_values do |items|
      items.sum { |detail| detail[:points] }
    end
    {
      model_version: WEIGHT_MODEL_VERSION,
      value: score,
      max: 100,
      raw_points_before_clamp: raw_score,
      confidence: confidence,
      decision: decision,
      byte_identity: byte_identity,
      high_confidence_threshold: HIGH_CONFIDENCE_THRESHOLD,
      points_by_tier: points_by_tier,
      breakdown: details
    }
  end

  def timestamp_close?(left, right, seconds:)
    return nil if left.blank? || right.blank?

    (left - right).abs <= seconds
  end

  def close_file_times?(left, right)
    return nil if left.blank? || right.blank?

    (Time.iso8601(left) - Time.iso8601(right)).abs <= 2
  rescue ArgumentError
    nil
  end

  def prior_media_review_fresh?(reviewed_at, left_mtime, right_mtime)
    return nil if reviewed_at.blank? || left_mtime.blank? || right_mtime.blank?

    review_time = Time.iso8601(reviewed_at)
    review_time >= Time.iso8601(left_mtime) && review_time >= Time.iso8601(right_mtime)
  rescue ArgumentError
    nil
  end

  def ffprobe_streams_match?(left, right)
    return nil if left.blank? || right.blank?

    fields = %w[codec_type codec_name width height sample_rate channels channel_layout]
    left.fetch(:streams) == right.fetch(:streams) ||
      left.fetch(:streams).map { |stream| stream.slice(*fields) } == right.fetch(:streams).map { |stream| stream.slice(*fields) }
  end

  def ffprobe_duration_match?(left, right)
    return nil if left.blank? || right.blank?

    left_duration = left.dig(:format, "duration").to_f
    right_duration = right.dig(:format, "duration").to_f
    (left_duration - right_duration).abs <= 0.25
  end

  def filesystem_evidence(asset)
    report = MediaRecoveryService.new.inspect_source(asset.id)
    {
      asset_id: asset.id,
      storage_state: report[:storage_state],
      actual_size_bytes: report[:actual_size_bytes],
      allocated_bytes: allocated_bytes(asset.file_path),
      modified_at: file_mtime(asset.file_path),
      size_matches_catalog: report[:actual_size_bytes] == asset.file_size_bytes,
      provider_state: report[:provider_state].presence
    }
  rescue Errno::ENOENT, Errno::EACCES
    { asset_id: asset.id, storage_state: "unavailable" }
  end

  def media_evidence(path)
    ffprobe = probe_ffprobe(path)
    exiftool = probe_exiftool(path)
    { ffprobe: ffprobe, exiftool: exiftool, exiftool_available: exiftool_available? }
  end

  def probe_ffprobe(path)
    output, _error, status = Open3.capture3(
      "ffprobe", "-v", "error", "-show_entries", FFPROBE_FIELDS, "-of", "json", path.to_s
    )
    return nil unless status.success?

    parsed = JSON.parse(output)
    format = parsed.fetch("format", {})
    streams = parsed.fetch("streams", []).map do |stream|
      safe_stream = stream.slice("codec_type", "codec_name", "width", "height", "pix_fmt", "r_frame_rate", "avg_frame_rate",
                                 "sample_rate", "channels", "channel_layout", "duration", "bit_rate")
      safe_stream["tags"] = stream.fetch("tags", {}).slice("creation_time", "handler_name")
      safe_stream
    end
    safe_format = format.slice("format_name", "duration", "size", "bit_rate")
    safe_format["tags"] = format.fetch("tags", {}).slice("creation_time", "encoder", "major_brand", "minor_version", "compatible_brands")
    { format: safe_format, streams: streams }
  rescue Errno::ENOENT, JSON::ParserError
    nil
  end

  def probe_exiftool(path)
    return nil unless exiftool_available?

    output, _error, status = Open3.capture3("exiftool", "-json", "-G1", "-a", "-s", *EXIFTOOL_FIELDS, path.to_s)
    return nil unless status.success?

    JSON.parse(output).first.to_h.except("SourceFile", "System:FileName")
  rescue Errno::ENOENT, JSON::ParserError
    nil
  end

  def exiftool_available?
    @exiftool_available ||= ENV.fetch("PATH", "").split(File::PATH_SEPARATOR).any? do |directory|
      File.executable?(File.join(directory, "exiftool"))
    end
  end

  def sha256_if_unchanged(asset, before)
    before_stat = File.stat(asset.file_path)
    raise ArgumentError, "Asset ##{asset.id} changed or is no longer resident." unless before[:storage_state] == "local" && before_stat.size == asset.file_size_bytes

    digest = Digest::SHA256.file(asset.file_path).hexdigest
    after_stat = File.stat(asset.file_path)
    unchanged = before_stat.size == after_stat.size && before_stat.mtime == after_stat.mtime && before_stat.ino == after_stat.ino
    raise ArgumentError, "Asset ##{asset.id} changed during hashing." unless unchanged

    digest
  end

  def allocated_bytes(path)
    File.stat(path).blocks * 512
  rescue Errno::ENOENT, Errno::EACCES
    nil
  end

  def file_mtime(path)
    File.stat(path).mtime.utc.iso8601(6)
  rescue Errno::ENOENT, Errno::EACCES
    nil
  end

  def both_local?(left, right)
    left[:storage_state] == "local" && right[:storage_state] == "local"
  end
end
