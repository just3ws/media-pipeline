# frozen_string_literal: true

class PostPublishDispatcher
  class << self
    def dispatch!(asset, run_id: nil)
      new(asset, run_id: run_id).dispatch!
    end
  end

  def initialize(asset, run_id: nil)
    @asset = asset
    @run_id = run_id
  end

  def dispatch!
    return PostPublishResult::Skipped.new(reason: "No video ID present") if @asset.video_id.blank?

    results = {}

    # Hook 1: Patreon Companion Post
    results[:patreon] = execute_hook("patreon_companion_post") do
      PatreonCompanionPostService.stage_post!(@asset, run_id: @run_id)
    end

    if defined?(PanoramicTrailService)
      PanoramicTrailService.checkpoint!(
        asset: @asset,
        run_id: @run_id,
        point_id: "post_publish.complete",
        stage: "canonical_transcription",
        component: "media-pipeline",
        outcome: "exit",
        details: { "executed_hooks" => results.keys.map(&:to_s) }
      )
    end

    results
  end

  private

  def execute_hook(name)
    Rails.logger.info("PostPublishDispatcher: Executing hook '#{name}' for asset ##{@asset.id}")
    result = yield
    unless result.is_a?(PostPublishResult::Staged) || result.is_a?(PostPublishResult::Skipped)
      raise TypeError, "Unsupported post-publish hook result"
    end

    event_type = result.is_a?(PostPublishResult::Skipped) ? "post_publish_hook_skipped" : "post_publish_hook_completed"
    details = { "hook" => name, "result" => result.status }
    details["reason"] = result.reason if result.is_a?(PostPublishResult::Skipped)
    @asset.record_event!(event_type, details: details)
    result
  rescue StandardError => e
    Rails.logger.error("PostPublishDispatcher: Hook '#{name}' failed for asset ##{@asset.id}: #{e.message}")
    @asset.record_event!("post_publish_hook_failed", details: { "hook" => name, "error" => e.message })
    PostPublishResult::Failed.new(error: e.message.presence || e.class.name)
  end
end
