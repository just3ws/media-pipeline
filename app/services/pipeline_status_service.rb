# frozen_string_literal: true

class PipelineStatusService
  def self.payload
    counts = MediaAsset.group(:status).count
    OtelMetricsService.record_queue_snapshot(counts: counts)
    target_counts = MediaAsset.group(:media_target_id).count
    staged_cards = staged_card_payloads
    enriched_cards = enriched_card_payloads

    targets = MediaTarget.all.map do |t|
      {
        slug: t.slug,
        series_name: t.series_name,
        playlist_id: t.playlist_id,
        asset_count: target_counts[t.id] || 0
      }
    end

    recent_events = MediaAsset.includes(:media_target, :media_asset_events).order(updated_at: :desc).limit(10).map do |a|
      {
        id: a.id,
        filename: a.filename,
        title: a.title,
        status: a.status,
        target: a.media_target&.slug,
        video_id: a.video_id,
        evergreen: a.evergreen?,
        source_storage: a.source_storage,
        error: a.error_message,
        updated_at: a.updated_at.iso8601
      }
    end

    {
      service: "media-pipeline",
      timestamp: Time.current.iso8601,
      port: PipelineConfigService.port,
      host: PipelineConfigService.host,
      pipeline_config: PipelineConfigService.pipeline,
      identity_coverage: {
        fingerprinted: MediaAsset.where.not(content_sha256: nil).count,
        linked_duplicates: MediaAsset.where.not(duplicate_of_id: nil).count,
        unverified: MediaAsset.where(content_sha256: nil, duplicate_of_id: nil).count
      },
      stages: PipelineConfigService.stages,
      swimlanes: PipelineConfigService.swimlanes,
      queue_paused: (defined?(SolidQueue::Queue) ? PipelineConfigService.lane_queues.any? { |name| SolidQueue::Queue.find_by_name(name)&.paused? } : false),
      queues: {
        staged: staged_cards.size,
        hydrating: counts["hydrating"] || 0,
        pending: counts["pending"] || 0,
        processing: (counts["processing"] || 0) + (counts["enriching"] || 0),
        enriching: counts["enriching"] || 0,
        enriched: counts["enriched"] || 0,
        quota_wait: enriched_cards.count { |asset| asset[:quota_wait] },
        publishing: (counts["publishing"] || 0) + (counts["uploaded"] || 0),
        blocked: counts["blocked"] || 0,
        failed: counts["failed"] || 0,
        duplicate: counts["duplicate"] || 0,
        canceled: counts["canceled"] || 0,
        processed: counts["processed"] || 0
      },
      queue_items: {
        staged: staged_cards,
        hydrating: hydrating_card_payloads,
        pending: pending_card_payloads,
        processing: processing_card_payloads,
        enriched: enriched_cards,
        publishing: publishing_card_payloads,
        processed: processed_card_payloads,
        blocked: blocked_card_payloads,
        failed: failed_card_payloads
      },
      quota: {
        in_cooldown: YoutubeQuotaService.in_cooldown?,
        resets_at: (YoutubeQuotaService.next_reset_time.iso8601 if YoutubeQuotaService.in_cooldown?),
        reason: (File.exist?(YoutubeQuotaService::COOLDOWN_FILE) ? (JSON.parse(File.read(YoutubeQuotaService::COOLDOWN_FILE))["reason"] rescue nil) : nil),
        daily_budget: PipelineConfigService.daily_budget,
        spent_today: YoutubeQuotaService.current_spent_units,
        remaining_units: YoutubeQuotaService.remaining_units,
        video_insert_daily_limit: YoutubeQuotaService.daily_video_upload_limit,
        video_insert_calls_used: YoutubeQuotaService.current_video_upload_calls,
        video_insert_calls_remaining: YoutubeQuotaService.remaining_video_upload_calls,
        costs: PipelineConfigService.quota_costs
      },
      telemetry: {
        collector_online: otel_collector_online?,
        endpoint: PipelineConfigService.otel_endpoint
      },
      panoramic: PanoramicAuditService.status_pulse,
      round_robin: RoundRobinPublishSelectorService.status_payload,
      targets: targets,
      recent_events: recent_events
    }
  end

  def self.staged_count
    staged_card_payloads.size
  end

  def self.staged_card_payloads
    bases = PipelineConfigService.unique_intake_roots
    cards = []
    seen = {}
    MediaTarget.find_each do |target|
      bases.each do |base|
        dir = File.join(base, target.slug, "staged")
        next unless Dir.exist?(dir) rescue false

        candidate_paths = begin
          Dir.glob(File.join(dir, "*.{mp4,mov,m4v,mkv}"))
        rescue Errno::EPERM => e
          Rails.logger.debug("PipelineStatusService: cannot read staged dir #{dir}: #{e.message}")
          []
        rescue SystemCallError => e
          Rails.logger.warn("PipelineStatusService: cannot read staged dir #{dir}: #{e.message}")
          []
        end

        candidate_paths.each do |path|
          fname = File.basename(path)
          next if seen[fname]

          seen[fname] = true
          sz = (File.size(path) rescue 0)
          rec_time = StagingPromotionService.parse_recording_date(fname, path)

          cards << {
            id: nil,
            filename: fname,
            title: "Staged Candidate: #{fname}",
            target_slug: target.slug,
            target_series_name: target.series_name,
            size_bytes: sz,
            size_formatted: StagingPromotionService.format_size(sz),
            file_path: path,
            recorded_at: rec_time&.iso8601,
            recorded_date_formatted: rec_time ? rec_time.strftime("%b %-d, %Y") : nil,
            recorded_time_formatted: rec_time ? rec_time.strftime("%-I:%M %p") : nil,
            relative_age: rec_time ? "#{ActionController::Base.helpers.time_ago_in_words(rec_time)} ago" : nil,
            updated_at: (File.mtime(path)&.iso8601 rescue Time.current.iso8601),
            summary_badges: ["STAGED_AIRLOCK"]
          }
        end
      end
    end

    # Also discover unassigned staging roots (e.g. direct phone uploads to channel root staged/)
    parent_staging_dirs = bases.map { |b| [File.join(b, "staged"), File.join(File.dirname(b), "staged")] }.flatten.uniq
    parent_staging_dirs.each do |dir|
      next unless Dir.exist?(dir) rescue false

      candidate_paths = begin
        Dir.glob(File.join(dir, "*.{mp4,mov,m4v,mkv}"))
      rescue SystemCallError => e
        Rails.logger.warn("PipelineStatusService: cannot read parent staged dir #{dir}: #{e.message}")
        []
      end

      candidate_paths.each do |path|
        fname = File.basename(path)
        next if seen[fname]

        seen[fname] = true
        sz = (File.size(path) rescue 0)
        rec_time = StagingPromotionService.parse_recording_date(fname, path)

        cards << {
          id: nil,
          filename: fname,
          title: "Staged Candidate: #{fname}",
          target_slug: "unassigned",
          target_series_name: "Unassigned Staging",
          size_bytes: sz,
          size_formatted: StagingPromotionService.format_size(sz),
          file_path: path,
          recorded_at: rec_time&.iso8601,
          recorded_date_formatted: rec_time ? rec_time.strftime("%b %-d, %Y") : nil,
          recorded_time_formatted: rec_time ? rec_time.strftime("%-I:%M %p") : nil,
          relative_age: rec_time ? "#{ActionController::Base.helpers.time_ago_in_words(rec_time)} ago" : nil,
          updated_at: (File.mtime(path)&.iso8601 rescue Time.current.iso8601),
          summary_badges: ["STAGED_AIRLOCK", "NEEDS_TARGET"]
        }
      end
    end

    cards.sort_by { |c| c[:recorded_at] || "" }.reverse
  end

  def self.pending_card_payloads
    assets = MediaAsset.includes(:media_target).where(status: :pending).order(created_at: :asc)
    assets.each_with_index.map do |a, idx|
      {
        id: a.id,
        status: a.status,
        filename: a.filename,
        title: a.title.presence || a.filename,
        target_slug: a.media_target&.slug,
        target_series_name: a.media_target&.series_name,
        size_bytes: a.file_size_bytes || (File.size(a.file_path) rescue 0),
        created_at: a.created_at.iso8601,
        fifo_index: idx + 1,
        is_next: idx.zero?,
        summary_badges: build_substate_badges(a)
      }
    end
  end

  def self.hydrating_card_payloads
    assets = MediaAsset.includes(:media_target).where(status: :hydrating).order(updated_at: :asc).to_a
    events_by_asset = latest_event_by_asset(assets)
    progress_by_asset = latest_event_by_asset(assets, event_type: "hydration_progress")
    assets.map do |asset|
      latest_event = events_by_asset[asset.id]
      progress_event = progress_by_asset[asset.id]
      progress_details = progress_event&.details || {}
      {
        id: asset.id,
        status: asset.status,
        filename: asset.filename,
        title: asset.title.presence || asset.filename,
        target_slug: asset.media_target&.slug,
        target_series_name: asset.media_target&.series_name,
        size_bytes: asset.file_size_bytes,
        updated_at: (latest_event&.created_at || asset.updated_at).iso8601,
        elapsed_seconds: (Time.current - (latest_event&.created_at || asset.updated_at)).to_i,
        current_step: latest_event&.event_type || "hydration_started",
        progress_percent: progress_details["progress_percent"].to_i,
        bytes_received: progress_details["bytes_received"].to_i,
        total_bytes: progress_details["total_bytes"].to_i,
        error_message: asset.error_message,
        summary_badges: build_substate_badges(asset)
      }
    end
  end

  def self.processing_card_payloads
    assets = MediaAsset.includes(:media_target).where(status: [:processing, :enriching]).to_a
    events_by_asset = latest_event_by_asset(assets)
    assets.map do |a|
      latest_event = events_by_asset[a.id]
      elapsed = (Time.current - a.updated_at).to_i
      {
        id: a.id,
        status: a.status,
        filename: a.filename,
        title: a.title.presence || a.filename,
        target_slug: a.media_target&.slug,
        target_series_name: a.media_target&.series_name,
        size_bytes: a.file_size_bytes || (File.size(a.file_path) rescue 0),
        updated_at: a.updated_at.iso8601,
        elapsed_seconds: elapsed,
        current_step: latest_event&.event_type || "processing_started",
        summary_badges: build_substate_badges(a)
      }
    end
  end

  def self.enriched_card_payloads
    assets = MediaAsset.includes(:media_target).where(status: :enriched).order(recorded_at: :asc, created_at: :asc).to_a
    next_candidate = RoundRobinPublishSelectorService.peek_candidate
    quota_cooldown = YoutubeQuotaService.in_cooldown?
    remaining_units = YoutubeQuotaService.remaining_units
    remaining_upload_calls = YoutubeQuotaService.remaining_video_upload_calls
    publish_cost = PipelineConfigService.publish_unit_cost
    quota_resets_at = YoutubeQuotaService.next_reset_time.iso8601
    assets.each_with_index.map do |a, idx|
      upload_required = a.video_id.blank? && a.youtube_upload_session_url.blank?
      quota_wait_reason =
        if quota_cooldown
          "YouTube API quota cooldown is active"
        elsif remaining_units < publish_cost
          "Daily YouTube publish quota is depleted"
        elsif upload_required && remaining_upload_calls < 1
          "Daily YouTube upload-call limit is reached"
        end
      {
        id: a.id,
        status: a.status,
        filename: a.filename,
        title: a.title.presence || a.filename,
        target_slug: a.media_target&.slug,
        target_series_name: a.media_target&.series_name,
        size_bytes: a.file_size_bytes || (File.size(a.file_path) rescue 0),
        recorded_at: a.recorded_at&.iso8601,
        updated_at: a.updated_at.iso8601,
        has_transcript: a.transcript_text.present?,
        fifo_index: idx + 1,
        is_next: (next_candidate&.id == a.id),
        quota_wait: quota_wait_reason.present?,
        quota_wait_reason: quota_wait_reason,
        quota_resets_at: (quota_resets_at if quota_wait_reason.present?),
        summary_badges: build_substate_badges(a)
      }
    end
  end

  def self.publishing_card_payloads
    assets = MediaAsset.includes(:media_target).where(status: [:publishing, :uploaded]).to_a
    events_by_asset = latest_event_by_asset(assets)
    assets.map do |a|
      latest_event = events_by_asset[a.id]
      elapsed = (Time.current - a.updated_at).to_i
      {
        id: a.id,
        status: a.status,
        filename: a.filename,
        title: a.title.presence || a.filename,
        target_slug: a.media_target&.slug,
        target_series_name: a.media_target&.series_name,
        video_id: a.video_id,
        size_bytes: a.file_size_bytes || (File.size(a.file_path) rescue 0),
        updated_at: a.updated_at.iso8601,
        elapsed_seconds: elapsed,
        current_step: latest_event&.event_type || "publishing_started",
        summary_badges: build_substate_badges(a)
      }
    end
  end

  def self.processed_card_payloads(limit = 12)
    assets = MediaAsset.includes(:media_target, :media_asset_events).where(status: :processed).order(updated_at: :desc).limit(limit)
    assets.map do |a|
      {
        id: a.id,
        filename: a.filename,
        title: a.title.presence || a.filename,
        target_slug: a.media_target&.slug,
        target_series_name: a.media_target&.series_name,
        video_id: a.video_id,
        youtube_url: a.video_id.present? ? "https://www.youtube.com/watch?v=#{a.video_id}" : nil,
        playlist_id: a.youtube_playlist_id || a.media_target&.playlist_id,
        evergreen: a.evergreen?,
        source_storage: a.source_storage,
        duration_seconds: a.duration_seconds,
        duration_formatted: format_duration(a.duration_seconds),
        has_captions: a.transcript_vtt.present?,
        latitude: a.latitude&.to_f,
        longitude: a.longitude&.to_f,
        published_at: a.published_at&.iso8601,
        updated_at: a.updated_at.iso8601,
        summary_badges: build_substate_badges(a)
      }
    end
  end

  def self.blocked_card_payloads
    assets = MediaAsset.includes(:media_target, :media_asset_events).where(status: :blocked).order(updated_at: :desc)
    assets.map do |a|
      {
        id: a.id,
        status: a.status,
        filename: a.filename,
        title: a.title.presence || a.filename,
        target_slug: a.media_target&.slug,
        target_series_name: a.media_target&.series_name,
        error_message: a.error_message.presence || "Blocked for operator review",
        resets_at: YoutubeQuotaService.next_reset_time.iso8601,
        updated_at: a.updated_at.iso8601,
        summary_badges: build_substate_badges(a)
      }
    end
  end

  def self.failed_card_payloads
    assets = MediaAsset.includes(:media_target).where(status: :failed).order(updated_at: :desc).to_a
    events_by_asset = relevant_badge_events_by_asset(assets)
    assets.map do |a|
      {
        id: a.id,
        status: a.status,
        filename: a.filename,
        title: a.title.presence || a.filename,
        target_slug: a.media_target&.slug,
        target_series_name: a.media_target&.series_name,
        error_message: a.error_message,
        updated_at: a.updated_at.iso8601,
        summary_badges: build_substate_badges(a, events: events_by_asset[a.id] || [])
      }
    end
  end

  def self.build_substate_badges(asset, events: nil)
    is_proc = asset.status == "processing"
    is_done = asset.status == "processed"
    failed_stage = failed_stage_for(asset, events: events)

    events ||= asset.media_asset_events.to_a
    has_wav = events.any? { |event| event.event_type == "audio_extracted" }
    has_trans = events.any? { |event| event.event_type == "transcription_completed" }
    has_meta = asset.title.present? && asset.description.present?
    has_yt = asset.video_id.present?
    has_caps = asset.video_id.present? && events.any? { |event| event.event_type == "captions_uploaded" }

    [
      {
        key: "ingress",
        label: "Ingress",
        status: "completed"
      },
      {
        key: "dsp",
        label: "DSP WAV",
        status: failed_stage == "dsp" ? "failed" : (has_wav ? "completed" : (is_proc ? "in_progress" : "pending"))
      },
      {
        key: "whisper",
        label: has_trans ? "Whisper STT" : (asset.transcript_text.present? ? "Whisper STT · run reference missing" : "Whisper STT"),
        status: failed_stage == "whisper" ? "failed" : (has_trans ? "completed" : (is_proc && has_wav ? "in_progress" : "pending"))
      },
      {
        key: "metadata",
        label: "Metadata",
        status: failed_stage == "metadata" ? "failed" : (has_meta ? "completed" : (is_proc && has_trans ? "in_progress" : "pending"))
      },
      {
        key: "youtube",
        label: "YouTube API",
        status: failed_stage == "youtube" ? "failed" : (has_yt ? "completed" : (is_proc && has_meta ? "in_progress" : "pending"))
      },
      {
        key: "captions",
        label: "Captions",
        status: failed_stage == "captions" ? "failed" : (has_caps ? "completed" : "pending")
      },
      {
        key: "archive",
        label: "Archive",
        status: failed_stage == "archive" ? "failed" : (is_done ? "completed" : "pending")
      }
    ]
  end

  def self.failed_stage_for(asset, events: nil)
    return unless asset.failed?

    events ||= asset.media_asset_events.to_a
    failure_event = events.find { |event| event.event_type == "failed" }
    case failure_event&.details&.dig("lane")
    when "publish"
      return "youtube" if asset.video_id.blank?
      return "captions" if asset.transcript_vtt.present? && events.none? { |event| event.event_type == "captions_uploaded" }

      "youtube"
    when "enrich"
      return "dsp" if asset.duration_seconds.blank?
      return "whisper" if asset.transcript_text.blank?
      return "metadata" unless asset.title.present? && asset.description.present?

      "metadata"
    end
  end

  def self.latest_event_by_asset(assets, event_type: nil)
    ids = assets.map(&:id)
    return {} if ids.empty?

    events = MediaAssetEvent.where(media_asset_id: ids)
    events = events.where(event_type: event_type) if event_type
    events.select("DISTINCT ON (media_asset_id) media_asset_events.*")
          .order("media_asset_id, created_at DESC, id DESC").index_by(&:media_asset_id)
  end

  def self.relevant_badge_events_by_asset(assets)
    ids = assets.map(&:id)
    return {} if ids.empty?

    MediaAssetEvent.where(media_asset_id: ids, event_type: %w[failed audio_extracted captions_uploaded transcription_completed transcription_reused])
                   .order(created_at: :desc, id: :desc).to_a.group_by(&:media_asset_id)
  end

  def self.format_duration(seconds)
    return nil if seconds.blank? || seconds <= 0

    total_sec = seconds.round
    mins = total_sec / 60
    secs = total_sec % 60
    format("%02d:%02d", mins, secs)
  end

  def self.otel_collector_online?
    s = TCPSocket.new(PipelineConfigService.bind_host, PipelineConfigService.otel_port)
    s.close
    true
  rescue StandardError
    false
  end
end
