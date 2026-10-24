# frozen_string_literal: true

require "fileutils"

class ScanIntakeQueuesJob < ApplicationJob
  queue_as :default

  BASE_DIR = File.expand_path("~/.local/var/media_intake/whoistechcmty")

  def perform
    tracer = OpenTelemetry.tracer_provider.tracer("media-pipeline")
    tracer.in_span("queues.scan", attributes: { "base_dir" => BASE_DIR }) do |span|
      discovered = 0
      MediaTarget.find_each do |target|
        pending_dir = File.join(BASE_DIR, target.slug, "pending")
        next unless Dir.exist?(pending_dir)

        Dir.glob(File.join(pending_dir, "*.{mp4,mov,m4v,mkv}")).sort.each do |video_path|
          next unless stable_file?(video_path)

          filename = File.basename(video_path)
          asset = MediaAsset.find_or_initialize_by(
            media_target: target,
            filename: filename
          )

          next if asset.persisted? && (asset.processing? || asset.processed?)

          asset.assign_attributes(
            file_path: video_path,
            file_size_bytes: File.size(video_path),
            status: :pending
          )
          asset.save!
          discovered += 1

          ProcessMediaAssetJob.perform_later(asset.id)
        end
      end
      span.set_attribute("queues.discovered_count", discovered)
    end
  end

  private

  def stable_file?(path)
    return false unless File.exist?(path)

    s1 = File.size(path)
    sleep 0.5
    return false unless File.exist?(path)

    s2 = File.size(path)
    s1 == s2 && s1.positive?
  end
end
