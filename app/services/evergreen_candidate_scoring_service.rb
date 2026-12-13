# frozen_string_literal: true

class EvergreenCandidateScoringService
  EXCLUDED_TARGET_SLUGS = %w[the-sound-above].freeze
  MIN_BASELINE_VIEWS = 5.0
  BREAKOUT_MULTIPLIER = 5.0
  MIN_BREAKOUT_VIEWS = 25
  MIN_VELOCITY_7D = 15
  SUBSTANTIVE_MIN_DURATION_SECONDS = 600
  SUBSTANTIVE_MIN_WORDS = 400
  SUBSTANTIVE_TOPIC_PATTERN = /\b(software craftsmanship|architecture|systems?|legacy|refactor(?:ing)?|testing|tdd|ai|llm|panoramic|observability|neurodivergen\w+|stoic\w*|craftsmanship|code complete|process cinema)\b/i

  POSITIVE_COMMENT_PATTERN = /\b(love|loved|great|awesome|amazing|nice|cool|helpful|thanks|thank you|haha|lol|fantastic|incredible|sick|rad|dope|killer|brilliant|gold|classic|subbed|subscribed)\b|👍|❤️|🔥|👏|🙌|😂|😍/i
  NEGATIVE_COMMENT_PATTERN = /\b(spam|scam|trash|terrible|worst|garbage|boring|unsubscribe|clickbait|fake)\b/i

  class << self
    def evaluate!(apply: false, sync_comments: false, client: nil, min_reserve: YoutubeDatalakeSyncService::DEFAULT_MIN_QUOTA_RESERVE)
      assets = owned_published_assets.to_a
      videos_by_id = YoutubeVideo.where(video_id: assets.filter_map(&:video_id).uniq).includes(:snapshots).index_by(&:video_id)
      baselines = compute_cohort_baselines(assets, videos_by_id)

      comments_synced = 0
      if sync_comments && client
        comments_synced = sync_comment_triage!(assets, videos_by_id, client: client, min_reserve: min_reserve)
      end

      scored = assets.filter_map do |asset|
        video = videos_by_id[asset.video_id]
        next unless video

        score_asset(asset, video, baselines)
      end

      candidates_marked = 0
      studio_drift_detected = 0

      if apply
        scored.select { |entry| entry[:qualifies] }.each do |entry|
          asset = entry[:asset]
          studio_drift_detected += 1 if entry[:reasons].include?("studio_public_drift")
          next if asset.evergreen? || asset.evergreen_requested? || asset.evergreen_candidate?

          asset.update!(evergreen_candidate: true)
          asset.record_event!(
            "evergreen_candidate_detected",
            from_status: asset.status,
            to_status: asset.status,
            details: entry.except(:asset).transform_keys(&:to_s)
          )
          candidates_marked += 1
        end
      end

      {
        evaluated: scored.size,
        candidates_marked: candidates_marked,
        studio_drift_detected: studio_drift_detected,
        comments_synced: comments_synced,
        top_candidates: scored.select { |e| e[:qualifies] }.sort_by { |e| -e[:score] }.first(25)
      }
    end

    def qualifies?(asset)
      return false unless asset&.video_id.present?
      return true if asset.evergreen_candidate?

      video = YoutubeVideo.includes(:snapshots).find_by(video_id: asset.video_id)
      return false unless video

      assets = owned_published_assets.where(media_target_id: asset.media_target_id).to_a
      videos_by_id = YoutubeVideo.where(video_id: assets.filter_map(&:video_id).uniq).index_by(&:video_id)
      videos_by_id[video.video_id] ||= video
      baselines = compute_cohort_baselines(assets, videos_by_id)

      score_asset(asset, video, baselines)[:qualifies]
    end

    def classify_comments(threads)
      positive = 0
      negative = 0
      samples = []

      Array(threads).each do |thread|
        text = thread["text"].to_s.strip
        next if text.empty?

        if text.match?(NEGATIVE_COMMENT_PATTERN) && !text.match?(POSITIVE_COMMENT_PATTERN)
          negative += 1
        elsif text.match?(POSITIVE_COMMENT_PATTERN) || thread["like_count"].to_i.positive?
          positive += 1
          samples << { "author" => thread["author"], "text" => text.truncate(160), "likes" => thread["like_count"].to_i } if samples.size < 3
        end
      end

      {
        "positive_count" => positive,
        "negative_count" => negative,
        "total_checked" => Array(threads).size,
        "samples" => samples,
        "triaged_at" => Time.current.iso8601
      }
    end

    private

    def owned_published_assets
      MediaAsset.includes(:media_target)
                .joins(:media_target)
                .where.not(video_id: [nil, ""])
                .where.not(media_targets: { slug: EXCLUDED_TARGET_SLUGS })
    end

    def asset_format(asset, video)
      duration = video&.duration_seconds.to_i
      return :short if duration.positive? && duration <= 60
      return :short if asset.title.to_s.match?(/\bshort\b|#shorts/i)

      :long_form
    end

    def compute_cohort_baselines(assets, videos_by_id)
      grouped = Hash.new { |h, k| h[k] = [] }
      assets.each do |asset|
        video = videos_by_id[asset.video_id]
        next unless video

        grouped[[asset.media_target_id, asset_format(asset, video)]] << video.view_count.to_i
      end

      grouped.transform_values do |counts|
        sorted = counts.sort
        median = if sorted.empty?
                   MIN_BASELINE_VIEWS
        elsif sorted.length.odd?
                   sorted[sorted.length / 2].to_f
        else
                   (sorted[(sorted.length / 2) - 1] + sorted[sorted.length / 2]) / 2.0
        end
        [median, MIN_BASELINE_VIEWS].max
      end
    end

    def velocity_7d_for(video)
      snapshots = video.snapshots.sort_by(&:captured_on)
      return 0 if snapshots.size < 2

      latest = snapshots.last
      cutoff = latest.captured_on - 7.days
      baseline = snapshots.reverse.find { |s| s.captured_on <= cutoff } || snapshots.first
      [latest.view_count.to_i - baseline.view_count.to_i, 0].max
    end

    def score_asset(asset, video, baselines)
      fmt = asset_format(asset, video)
      cohort_median = baselines.fetch([asset.media_target_id, fmt], MIN_BASELINE_VIEWS)
      views = video.view_count.to_i
      likes = video.like_count.to_i
      comments = video.comment_count.to_i
      triage = video.raw_payload.is_a?(Hash) ? video.raw_payload["comment_triage"] : nil
      positive_comments = triage.is_a?(Hash) ? triage["positive_count"].to_i : nil

      velocity_7d = velocity_7d_for(video)
      views_multiple = (views / cohort_median).round(2)
      breakout_floor = [cohort_median * BREAKOUT_MULTIPLIER, MIN_BREAKOUT_VIEWS].max

      reasons = []
      reasons << "likes" if likes.positive?
      if positive_comments
        reasons << "positive_comments" if positive_comments.positive?
      elsif comments.positive?
        reasons << "comments"
      end
      reasons << "views_breakout" if views >= breakout_floor
      reasons << "velocity_7d" if velocity_7d >= MIN_VELOCITY_7D
      reasons << "studio_public_drift" if video.privacy_status == "public" && asset.privacy == "private"
      reasons << "substantive_long_form" if substantive_long_form?(asset, video, fmt)

      comment_score = (positive_comments || comments) * 30.0
      depth_score = reasons.include?("substantive_long_form") ? 25.0 : 0.0
      score = (comment_score + (likes * 10.0) + (views_multiple * 4.0) + velocity_7d + depth_score).round(2)

      {
        asset: asset,
        asset_id: asset.id,
        video_id: asset.video_id,
        title: asset.title,
        target_slug: asset.media_target.slug,
        format: fmt.to_s,
        views: views,
        likes: likes,
        comments: comments,
        positive_comments: positive_comments,
        cohort_median: cohort_median,
        views_multiple: views_multiple,
        velocity_7d: velocity_7d,
        score: score,
        reasons: reasons,
        qualifies: reasons.any?
      }
    end

    def substantive_long_form?(asset, video, fmt)
      return false unless fmt == :long_form

      duration = [asset.duration_seconds.to_f, video&.duration_seconds.to_f].max
      return false if duration < SUBSTANTIVE_MIN_DURATION_SECONDS

      transcript = asset.transcript_text.to_s
      return false if transcript.split.size < SUBSTANTIVE_MIN_WORDS

      "#{asset.title}\n#{transcript}".match?(SUBSTANTIVE_TOPIC_PATTERN)
    end

    def sync_comment_triage!(assets, videos_by_id, client:, min_reserve:)
      synced = 0
      assets.each do |asset|
        video = videos_by_id[asset.video_id]
        next unless video && video.comment_count.to_i.positive?

        payload = video.raw_payload.is_a?(Hash) ? video.raw_payload.dup : {}
        cached_count = payload.dig("comment_triage", "comment_count").to_i
        next if cached_count >= video.comment_count.to_i
        break if YoutubeQuotaService.remaining_units <= min_reserve

        threads = client.get_comment_threads(video.video_id)
        triage = classify_comments(threads).merge("comment_count" => video.comment_count.to_i)
        payload["comment_triage"] = triage
        video.update!(raw_payload: payload)
        synced += 1
      rescue StandardError => e
        Rails.logger.warn("[EvergreenCandidateScoringService] Failed syncing comments for #{video&.video_id}: #{e.message}")
      end
      synced
    end
  end
end
