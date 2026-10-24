# frozen_string_literal: true

class PipelineStatusService
  def self.payload
    counts = MediaAsset.group(:status).count

    targets = MediaTarget.all.map do |t|
      {
        slug: t.slug,
        series_name: t.series_name,
        playlist_id: t.playlist_id,
        asset_count: t.media_assets.count
      }
    end

    recent_events = MediaAsset.order(updated_at: :desc).limit(10).map do |a|
      {
        id: a.id,
        filename: a.filename,
        title: a.title,
        status: a.status,
        target: a.media_target&.slug,
        video_id: a.video_id,
        error: a.error_message,
        updated_at: a.updated_at.iso8601
      }
    end

    {
      service: "media-pipeline",
      timestamp: Time.current.iso8601,
      port: 32000,
      host: "media-pipeline.localhost",
      queues: {
        pending: counts["pending"] || 0,
        processing: counts["processing"] || 0,
        blocked: counts["blocked"] || 0,
        failed: counts["failed"] || 0,
        processed: counts["processed"] || 0
      },
      quota: {
        in_cooldown: false,
        resets_at: nil,
        reason: nil
      },
      telemetry: {
        collector_online: otel_collector_online?,
        endpoint: ENV.fetch("OTEL_EXPORTER_OTLP_ENDPOINT", "http://127.0.0.1:4318")
      },
      targets: targets,
      recent_events: recent_events
    }
  end

  def self.otel_collector_online?
    s = TCPSocket.new("127.0.0.1", 4318)
    s.close
    true
  rescue StandardError
    false
  end
end
