# frozen_string_literal: true

class TranscriptTimelineService
  DEFAULT_MAX_DISTANCE = 0.48
  DEFAULT_LIMIT = 60
  MAX_TOPICS = 8
  RAW_CAMERA_SLUGS = %w[ramblin-amblin the-sound-above studio-workbench].freeze
  VID_FILENAME_PATTERN = /\AVID_(\d{4})(\d{2})(\d{2})_(\d{2})(\d{2})(\d{2})/
  CENTRAL_TZ = "America/Chicago"

  class << self
    def query(topics:, target_id: nil, target_slug: nil, from: nil, to: nil,
      max_distance: DEFAULT_MAX_DISTANCE, limit: DEFAULT_LIMIT, include_overlaps: false)
      topic_list = normalize_topics(topics)
      return empty_result(topic_list) if topic_list.empty?

      resolved_target_id = resolve_target_id(target_id: target_id, target_slug: target_slug)
      from_time = parse_bound(from, end_of_period: false)
      to_time = parse_bound(to, end_of_period: true)
      distance_limit = (max_distance || DEFAULT_MAX_DISTANCE).to_f.clamp(0.1, 1.0)
      clamped_limit = limit.to_i.clamp(1, 250)

      all_events = topic_list.flat_map do |topic|
        fetch_topic_events(
          topic,
          target_id: resolved_target_id,
          from_time: from_time,
          to_time: to_time,
          max_distance: distance_limit,
          per_topic_limit: clamped_limit
        )
      end

      sorted_events = all_events.sort_by do |ev|
        [ev[:sort_epoch], ev[:published_epoch], ev[:asset_id], ev[:start_seconds].to_f]
      end.first(clamped_limit)

      sorted_events.each { |ev| ev.delete(:sort_epoch); ev.delete(:published_epoch) }

      buckets = build_year_buckets(sorted_events, topic_list)
      topic_summary = build_topic_summary(sorted_events, topic_list)
      overlaps = include_overlaps ? audit_overlaps(target_id: resolved_target_id) : nil

      {
        topics: topic_list,
        total_events: sorted_events.size,
        years: buckets.map { |b| b[:year] },
        date_range: {
          earliest: sorted_events.first&.dig(:recorded_date),
          latest: sorted_events.last&.dig(:recorded_date)
        },
        topic_summary: topic_summary,
        buckets: buckets,
        events: sorted_events,
        overlaps: overlaps
      }.compact
    end

    def audit_overlaps(target_id: nil, target_slug: nil, limit: 25)
      scope = MediaAsset.joins(:media_target)
        .includes(:media_target)
        .where.not(recorded_at: nil, duration_seconds: nil)
        .where("duration_seconds > 0")
        .where.not(status: %w[canceled duplicate])

      if target_id.present?
        scope = scope.where(media_target_id: target_id)
      elsif target_slug.present?
        scope = scope.where(media_targets: { slug: target_slug })
      else
        scope = scope.where(media_targets: { slug: RAW_CAMERA_SLUGS })
      end

      timed = scope.map do |asset|
        interval = effective_interval(asset)
        next if interval[:confidence] == "date_only"

        {
          asset: asset,
          start_at: interval[:start_at],
          end_at: interval[:end_at],
          source: interval[:source]
        }
      end.compact.sort_by { |row| [row[:start_at].to_f, row[:asset].id] }

      anomalies = []
      timed.each_cons(2) do |prev, curr|
        next unless curr[:start_at] < prev[:end_at]

        overlap_seconds = (prev[:end_at] - curr[:start_at]).round(1)
        anomalies << {
          overlap_seconds: overlap_seconds,
          first: overlap_asset_summary(prev),
          second: overlap_asset_summary(curr)
        }
      end

      {
        checked_assets: timed.size,
        overlap_count: anomalies.size,
        anomalies: anomalies.first(limit)
      }
    end

    def effective_interval(asset)
      resolved = asset.temporal_provenance&.dig("resolved")
      if resolved.is_a?(Hash) && resolved["start_at"].present?
        start_at = Time.iso8601(resolved["start_at"]).utc
        end_at = resolved["end_at"].present? ? Time.iso8601(resolved["end_at"]).utc : start_at
        score = (asset.origin_confidence || resolved["confidence"]).to_i
        band = score >= 85 ? "high" : (score >= 60 ? "medium" : "date_only")
        return {
          start_at: start_at,
          end_at: end_at,
          source: resolved["primary_source"] || resolved["primary_kind"] || "provenance",
          confidence: band,
          confidence_score: score,
          superseded_exif: resolved["superseded_exif"] == true,
          lineage_milestones: Array(asset.temporal_provenance["lineage_milestones"])
        }
      end

      dur = asset.duration_seconds.to_f
      if (match = asset.filename.to_s.match(VID_FILENAME_PATTERN))
        zone = ActiveSupport::TimeZone[CENTRAL_TZ]
        start_at = zone.local(match[1].to_i, match[2].to_i, match[3].to_i, match[4].to_i, match[5].to_i, match[6].to_i).utc
        end_at = dur.positive? ? start_at + dur.seconds : start_at
        return { start_at: start_at, end_at: end_at, source: "filename_start", confidence: "high", confidence_score: 92, superseded_exif: false, lineage_milestones: [] }
      end

      rec = asset.recorded_at&.utc
      return { start_at: Time.at(0).utc, end_at: Time.at(0).utc, source: "missing", confidence: "unknown", confidence_score: 0, superseded_exif: false, lineage_milestones: [] } unless rec

      if rec.hour.zero? && rec.min.zero? && rec.sec.zero?
        end_at = dur.positive? ? rec + dur.seconds : rec
        return { start_at: rec, end_at: end_at, source: "archive_date", confidence: "date_only", confidence_score: 55, superseded_exif: false, lineage_milestones: [] }
      end

      if dur.positive?
        return { start_at: rec - dur.seconds, end_at: rec, source: "exif_end_anchored", confidence: "medium", confidence_score: 75, superseded_exif: false, lineage_milestones: [] }
      end

      { start_at: rec, end_at: rec, source: "recorded_at_point", confidence: "medium", confidence_score: 70, superseded_exif: false, lineage_milestones: [] }
    end

    private

    def normalize_topics(topics)
      raw = topics.is_a?(Array) ? topics : topics.to_s.split(",")
      raw.map { |t| t.to_s.strip }.reject(&:blank?).uniq.first(MAX_TOPICS)
    end

    def resolve_target_id(target_id:, target_slug:)
      return target_id.to_i if target_id.present?
      return nil if target_slug.blank?

      MediaTarget.find_by(slug: target_slug.to_s)&.id
    end

    def parse_bound(value, end_of_period:)
      raw = value.to_s.strip
      return nil if raw.blank?

      if /\A\d{4}\z/.match?(raw)
        year = raw.to_i
        return end_of_period ? Time.utc(year, 12, 31, 23, 59, 59) : Time.utc(year, 1, 1, 0, 0, 0)
      end

      parsed = Time.zone.parse(raw)
      return nil unless parsed

      end_of_period && raw.length <= 10 ? parsed.end_of_day.utc : parsed.utc
    rescue ArgumentError
      nil
    end

    def fetch_topic_events(topic, target_id:, from_time:, to_time:, max_distance:, per_topic_limit:)
      base_scope = MediaAssetChunk.joins(media_asset: :media_target)
        .includes(media_asset: :media_target)
        .where.not(media_assets: { recorded_at: nil })
        .where.not(media_assets: { status: %w[canceled duplicate] })

      base_scope = base_scope.where(media_assets: { media_target_id: target_id }) if target_id.present?
      base_scope = base_scope.where("media_assets.recorded_at >= ?", from_time) if from_time.present?
      base_scope = base_scope.where("media_assets.recorded_at <= ?", to_time) if to_time.present?

      lexical_hits = base_scope.lexical_search(topic).limit(per_topic_limit).to_a

      query_vector = EmbeddingService.embed(topic)
      vector_hits = if query_vector.present?
        base_scope.where.not(embedding: nil)
          .nearest_neighbors(:embedding, query_vector, distance: "cosine")
          .first(per_topic_limit)
      else
        []
      end

      merged = {}
      lexical_hits.each do |chunk|
        merged[chunk.id] = { chunk: chunk, match_type: "lexical", distance: nil }
      end

      vector_hits.each do |chunk|
        dist = chunk.neighbor_distance.to_f
        next if dist > max_distance && !merged.key?(chunk.id)

        if merged.key?(chunk.id)
          merged[chunk.id][:match_type] = "hybrid"
          merged[chunk.id][:distance] = dist
        else
          merged[chunk.id] = { chunk: chunk, match_type: "vector", distance: dist }
        end
      end

      merged.values.map { |entry| format_event(topic, entry) }
    end

    def format_event(topic, entry)
      chunk = entry[:chunk]
      asset = chunk.media_asset
      interval = effective_interval(asset)
      start_sec = chunk.start_seconds.to_f
      occurred_at = interval[:start_at] + start_sec.seconds
      pub = asset.published_at || asset.created_at || occurred_at
      mm = (start_sec.to_i / 60)
      ss = (start_sec.to_i % 60)

      {
        topic: topic,
        asset_id: asset.id,
        chunk_id: chunk.id,
        title: asset.title.presence || asset.filename,
        series_slug: asset.media_target&.slug,
        series_name: asset.media_target&.series_name,
        recorded_date: occurred_at.strftime("%Y-%m-%d"),
        occurred_at: occurred_at.iso8601,
        year: occurred_at.year.to_s,
        timestamp_label: format("%02d:%02d", mm, ss),
        start_seconds: start_sec.round(1),
        end_seconds: chunk.end_seconds&.round(1),
        match_type: entry[:match_type],
        cosine_distance: entry[:distance]&.round(4),
        temporal_confidence: interval[:confidence],
        confidence_score: interval[:confidence_score],
        interval_source: interval[:source],
        superseded_exif: interval[:superseded_exif] == true,
        lineage_milestones: interval[:lineage_milestones] || [],
        excerpt: chunk.content.to_s.truncate(320),
        youtube_url: asset.video_id.present? ? "https://youtu.be/#{asset.video_id}?t=#{start_sec.to_i}" : nil,
        sort_epoch: occurred_at.to_f,
        published_epoch: pub.to_f
      }
    end

    def build_year_buckets(events, topic_list)
      by_year = Hash.new { |h, k| h[k] = topic_list.index_with { 0 } }
      events.each do |ev|
        by_year[ev[:year]][ev[:topic]] += 1
      end

      by_year.keys.sort.map do |year|
        counts = by_year[year]
        { year: year, total: counts.values.sum, topics: counts }
      end
    end

    def build_topic_summary(events, topic_list)
      topic_list.map do |topic|
        matching = events.select { |ev| ev[:topic] == topic }
        {
          topic: topic,
          count: matching.size,
          earliest: matching.first&.dig(:recorded_date),
          latest: matching.last&.dig(:recorded_date),
          series_counts: matching.group_by { |ev| ev[:series_slug] }.transform_values(&:size)
        }
      end
    end

    def overlap_asset_summary(row)
      asset = row[:asset]
      {
        asset_id: asset.id,
        filename: asset.filename,
        title: asset.title.presence || asset.filename,
        series_slug: asset.media_target&.slug,
        start_at: row[:start_at].iso8601,
        end_at: row[:end_at].iso8601,
        source: row[:source]
      }
    end

    def empty_result(topic_list)
      {
        topics: topic_list,
        total_events: 0,
        years: [],
        date_range: { earliest: nil, latest: nil },
        topic_summary: [],
        buckets: [],
        events: []
      }
    end
  end
end
