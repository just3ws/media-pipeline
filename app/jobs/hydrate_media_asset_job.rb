# frozen_string_literal: true

require "json"
require "open3"

class HydrateMediaAssetJob < ApplicationJob
  include MediaStaging
  include MediaLaneFailure

  queue_as :media_hydrate
  limits_concurrency to: 1, key: ->(_asset_id) { PipelineConfigService.hydrate_concurrency_key }, duration: 1.hour

  def perform(asset_id)
    asset = MediaAsset.find(asset_id)
    return if asset.canceled? || asset.duplicate?
    return if asset.honor_cancellation!
    return unless asset.hydrating?

    slug = asset.media_target&.slug || "global"
    run_id = PanoramicTrailService.ensure_run!(
      asset: asset,
      trigger: "hydration_job_received",
      boundary_uri: "maildir://#{slug}/hydrating"
    )
    asset.record_event!("hydration_started", from_status: "hydrating", to_status: "hydrating")
    last_progress_bucket = -1
    hydrated_ready = false
    working_file = PanoramicTrailService.measure(
      asset: asset,
      run_id: run_id,
      point_id: "hydration.materialize_and_validate",
      stage: "hydration",
      component: "media-pipeline",
      details: { "component_status" => "file_provider_materialization" },
      ingress_boundary_uri: "maildir://#{slug}/hydrating",
      egress_boundary_uri: "maildir://#{slug}/pending",
      error_boundary_uri: ->(err) { err.is_a?(StagingDeferred) ? "maildir://#{slug}/hydrating" : "maildir://#{slug}/failed/.error.log" },
      exception_outcome: ->(err) { err.is_a?(StagingDeferred) ? "deferred" : "error" }
    ) do
      working_file = stage_working_file(
        asset.file_path,
        lane: :hydrate,
        asset_id: asset.id,
        on_progress: lambda { |bytes, total|
          bucket = total.to_i.positive? ? (bytes * 100 / total).floor / 10 : 0
          if bucket > last_progress_bucket && bucket < 10
            last_progress_bucket = bucket
            asset.record_event!("hydration_progress", from_status: "hydrating", to_status: "hydrating", details: {
              "bytes_received" => bytes,
              "total_bytes" => total,
              "progress_percent" => bucket * 10
            })
          end
        },
        on_wait: lambda { |elapsed_seconds|
          asset.record_event!("hydration_waiting", from_status: "hydrating", to_status: "hydrating", details: {
            "phase" => "file_provider_materialization",
            "elapsed_seconds" => elapsed_seconds
          })
        }
      )
      return if asset.honor_cancellation!
      verify_hydrated_file!(asset, working_file)

      return unless MediaContentIdentityService.register!(asset, working_file)

      expected_size = File.size(working_file)
      asset.update!(file_size_bytes: expected_size)
      pending_path = asset.transition_queue_dir!("pending")
      unless pending_path.present? && File.dirname(pending_path).end_with?("/pending")
        raise "Could not move verified media into pending/"
      end
      asset.finish_hydration!
      asset.update!(error_message: nil, error_context: nil)
      asset.record_event!("hydration_completed", from_status: "hydrating", to_status: "pending", details: {
        "verified_size_bytes" => expected_size,
        "container" => @verified_container
      })
      PanoramicTrailService.record_effector!(boundary_uri: "maildir://#{slug}/pending")
      hydrated_ready = true
      working_file
    end

    EnrichMediaAssetJob.perform_later(asset.id) if hydrated_ready
  rescue StagingDeferred => e
    asset&.reload
    return unless asset&.hydrating?

    asset.record_event!("hydration_deferred", from_status: "hydrating", to_status: "hydrating", details: { "reason" => e.message })
    Rails.logger.info("HydrateMediaAssetJob: Asset #{asset.id} deferred (#{e.message}). Rescheduling.")
    self.class.set(wait: STAGING_DEFER_WAIT).perform_later(asset.id)
  rescue StandardError => e
    mark_lane_failed!(asset, e, from_status: "hydrating", lane: :hydrate) if asset
    raise
  ensure
    release_working_file(asset, working_file) if asset && working_file
  end

  private

  def verify_hydrated_file!(asset, path)
    raise "Hydrated source is missing or empty" unless File.file?(path) && File.size(path).positive?

    expected_size = asset.file_size_bytes.to_i
    actual_size = File.size(path)
    if expected_size.positive? && actual_size != expected_size
      raise "Hydrated source size mismatch: expected #{expected_size} bytes, received #{actual_size} bytes"
    end

    stdout, stderr, status = Open3.capture3(
      "ffprobe", "-v", "error", "-show_entries", "format=duration,size,format_name", "-of", "json", path
    )
    raise "ffprobe could not validate hydrated media: #{stderr.to_s.strip}" unless status.success?

    format = JSON.parse(stdout).fetch("format", {})
    raise "Hydrated media has no valid duration" unless format["duration"].to_f.positive?
    raise "Hydrated media size does not match the staged bytes" if format["size"].present? && format["size"].to_i != actual_size

    @verified_container = format.slice("format_name", "duration", "size")
  rescue Errno::ENOENT
    raise "ffprobe is unavailable; source remains recoverable for verification"
  rescue JSON::ParserError, KeyError => e
    raise "ffprobe returned invalid media metadata: #{e.message}"
  end
end
