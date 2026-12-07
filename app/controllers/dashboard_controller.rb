# frozen_string_literal: true

class DashboardController < ApplicationController
  def index
    @targets = MediaTarget.all
    @counts = MediaAsset.group(:status).count
    @staged_cards = PipelineStatusService.staged_card_payloads
    @counts["staged"] = @staged_cards.size
    @counts["processing"] = (@counts["processing"] || 0) + (@counts["enriching"] || 0)
    @counts["publishing"] = (@counts["publishing"] || 0) + (@counts["uploaded"] || 0)
    @recent_assets = MediaAsset.includes(:media_target).order(updated_at: :desc).limit(25)
    @catalog_assets = MediaAsset.includes(:media_target).order(recorded_at: :desc, updated_at: :desc).limit(256)

    # Configuration-Driven Pipeline & Swimlane Contexts
    @pipeline_config = PipelineConfigService.pipeline
    @pipeline_stages = PipelineConfigService.stages
    @swimlanes = PipelineConfigService.swimlanes
    @quota_config = PipelineConfigService.quota
    @quota_status = {
      other_units_spent: YoutubeQuotaService.current_spent_units,
      other_units_remaining: YoutubeQuotaService.remaining_units,
      other_units_daily_limit: YoutubeQuotaService.daily_budget,
      video_uploads_used: YoutubeQuotaService.current_video_upload_calls,
      video_uploads_remaining: YoutubeQuotaService.remaining_video_upload_calls,
      video_uploads_daily_limit: YoutubeQuotaService.daily_video_upload_limit,
      publish_other_units: PipelineConfigService.publish_unit_cost
    }
    @queue_items = {
      staged: @staged_cards,
      hydrating: PipelineStatusService.hydrating_card_payloads,
      pending: PipelineStatusService.pending_card_payloads,
      processing: PipelineStatusService.processing_card_payloads,
      enriched: PipelineStatusService.enriched_card_payloads,
      publishing: PipelineStatusService.publishing_card_payloads,
      processed: PipelineStatusService.processed_card_payloads,
      blocked: PipelineStatusService.blocked_card_payloads,
      failed: PipelineStatusService.failed_card_payloads
    }
    @counts["quota_wait"] = @queue_items[:enriched].count { |item| item[:quota_wait] }

    # Analytics & Distributions
    @assets_by_target = @targets.to_h { |t| [t.series_name, t.media_assets_count] }
    @sync_distribution = MediaAsset.group(:sync_state).count
    @recording_timeline = MediaAsset.where.not(recorded_at: nil).group("DATE(recorded_at)").count
    @total_assets = MediaAsset.count
    @transcription_jobs = TranscriptionJob.recent_first.limit(20)
    @total_transcripts = MediaAsset.where.not(transcript_text: [nil, ""]).count
    @youtube_summary = YoutubeRequestLoggerService.summary(days: 7)
    @recent_youtube_requests = YoutubeRequestLoggerService.read_entries(limit: 10)
    @daily_reports = DailyActivityReport.recent_first.limit(30)
    @latest_report = @daily_reports.first
    @evergreen_candidates = EvergreenCandidateScoringService.evaluate!(apply: false)[:top_candidates]
                              .reject { |entry| entry[:asset].evergreen? }
                              .first(10)

    # Sovereign YouTube Datalake, Drift & Multi-Day Publish Plan (0 API units)
    @datalake_summary = PipelineInquiryService.datalake(limit: 15)
    @drift_summary = PipelineInquiryService.drift(limit: 25)
    @publish_plan = PipelineInquiryService.plan(include_captions: true)
    @publish_plan_no_captions = PipelineInquiryService.plan(include_captions: false)
    @playlist_taxonomy = PipelineInquiryService.taxonomy
    @recurring_schedules = load_recurring_schedules
    @delayed_release_assets = load_delayed_release_assets
    @pending_queue_assets = load_pending_queue_assets

    # Content & Best Practices Quality Audit
    dash = "%\u2014%"
    @overlength_titles = MediaAsset.where("LENGTH(title) > 100")
    @overlength_descriptions = MediaAsset.where("LENGTH(description) > 5000")
    @em_dash_violations = MediaAsset.where("title LIKE ? OR description LIKE ? OR social_copy LIKE ?", dash, dash, dash)
    @missing_transcripts = MediaAsset.where(status: :processed).where("transcript_text IS NULL OR transcript_text = ''")
    @drifted_assets = MediaAsset.where(sync_state: "drift_detected")
    @audit_score = calculate_audit_score

    # Workshop & Teleprompter
    @recent_versions = MediaAssetVersion.includes(:media_asset).order(created_at: :desc).limit(15)
    @recent_events = MediaAssetEvent.includes(:media_asset).order(created_at: :desc).limit(20)
    @teleprompter_assets = MediaAsset.where.not(transcript_text: [nil, ""]).order(updated_at: :desc).limit(30)
    @sound_above_episodes = SoundAboveCurriculumService.episodes

    # Spatial History & Movement Cartography
    @mapped_assets = MediaAsset.where.not(latitude: nil).select(
      :id, :title, :filename, :video_id, :latitude, :longitude, :altitude, :recorded_at, :exif_metadata, :transcript_text
    ).map do |a|
      {
        id: a.id,
        title: a.title.presence || a.filename,
        video_id: a.video_id,
        lat: a.latitude.to_f,
        lng: a.longitude.to_f,
        alt: a.altitude,
        recorded_at: a.recorded_at&.strftime("%Y-%m-%d"),
        year: a.recorded_at&.year&.to_s,
        location_name: a.exif_metadata&.dig("location_name") || "Recorded Site",
        transcript_snippet: a.transcript_text.to_s.truncate(140)
      }
    end
  end

  private

  def calculate_audit_score
    total = MediaAsset.count
    return 100 if total.zero?

    violations = @overlength_titles.count + @overlength_descriptions.count + @em_dash_violations.count
    [((total - violations).to_f / total * 100).round, 0].max
  end

  def load_recurring_schedules
    return [] unless defined?(SolidQueue::RecurringTask)

    SolidQueue::RecurringTask.order(:key).map do |task|
      {
        key: task.key,
        schedule: task.schedule,
        class_name: task.class_name.presence || "Command",
        next_time: task.next_time&.in_time_zone(PipelineConfigService.operator_timezone)
      }
    end
  rescue StandardError
    []
  end

  def load_delayed_release_assets
    MediaAsset.where.not(sidecar_data: nil).filter_map do |asset|
      publish_at = asset.sidecar_data.is_a?(Hash) ? asset.sidecar_data["publish_at"] : nil
      next if publish_at.blank?

      {
        id: asset.id,
        title: asset.title.presence || asset.filename,
        status: asset.status,
        target_slug: asset.media_target&.slug,
        publish_at: Time.iso8601(publish_at.to_s).in_time_zone(PipelineConfigService.operator_timezone)
      }
    rescue ArgumentError
      nil
    end.sort_by { |item| item[:publish_at] }
  end

  def load_pending_queue_assets
    MediaAsset.where(status: [:pending, :hydrating, :processing, :enriched, :blocked])
              .includes(:media_target)
              .order(id: :desc)
              .limit(30)
  end
end
