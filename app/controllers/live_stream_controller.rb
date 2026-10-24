# frozen_string_literal: true

require "json"
require "socket"

class LiveStreamController < ApplicationController
  include ActionController::Live
  skip_before_action :verify_authenticity_token, only: [:scan, :sync_targets]

  def stream
    response.headers["Content-Type"] = "text/event-stream"
    response.headers["Cache-Control"] = "no-cache"
    response.headers["X-Accel-Buffering"] = "no"

    150.times do
      payload = ActiveRecord::Base.connection_pool.with_connection do
        build_status_payload
      end
      response.stream.write("event: pulse\ndata: #{payload.to_json}\n\n")
      sleep 2
    end
  rescue ActionController::Live::ClientDisconnected, IOError
    # Client disconnected cleanly
  ensure
    response.stream.close rescue nil
  end

  def status
    render json: build_status_payload
  end

  def scan
    ScanIntakeQueuesJob.perform_later
    respond_to do |format|
      format.html { redirect_to root_path, notice: "Queue scan initiated." }
      format.json { render json: { status: "enqueued", message: "ScanIntakeQueuesJob scheduled" } }
    end
  end

  def sync_targets
    TargetSyncService.sync
    respond_to do |format|
      format.html { redirect_to root_path, notice: "Targets synced from canonical source." }
      format.json { render json: { status: "ok", count: MediaTarget.count } }
    end
  end

  private

  def build_status_payload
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
      quota: quota_telemetry,
      telemetry: otel_collector_status,
      targets: targets,
      recent_events: recent_events
    }
  end

  def quota_telemetry
    cooldown_file = File.expand_path("~/.local/state/just3ws/youtube_quota_cooldown.json")
    if File.exist?(cooldown_file)
      data = JSON.parse(File.read(cooldown_file)) rescue {}
      resets_at = Time.parse(data["resets_at"]) rescue nil
      in_cooldown = resets_at ? Time.now < resets_at : false
      {
        in_cooldown: in_cooldown,
        resets_at: data["resets_at"],
        reason: data["reason"] || "Daily quota limit reached"
      }
    else
      { in_cooldown: false, resets_at: nil, reason: nil }
    end
  end

  def otel_collector_status
    s = TCPSocket.new("127.0.0.1", 4318)
    s.close
    { collector_online: true, endpoint: "http://127.0.0.1:4318" }
  rescue StandardError
    { collector_online: false, endpoint: "http://127.0.0.1:4318" }
  end
end
