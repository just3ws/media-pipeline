# frozen_string_literal: true

# EphemeralitySweepJob runs on a recurring schedule (and on-demand from Operations)
# so that rolling-horizon ephemerality (3-day window + 2-video carry tail + evergreen
# exemption) and playlist item deduplication execute even during periods when no
# new videos are uploaded.
class EphemeralitySweepJob < ApplicationJob
  queue_as :default

  def perform
    return 0 if YoutubeQuotaService.in_cooldown? || YoutubeQuotaService.remaining_units <= 0

    swept_targets = 0
    client = YoutubeClient.new

    MediaTarget.where(ephemerality_enabled: true).find_each do |target|
      EphemeralityService.reconcile!(target, client: client)
      swept_targets += 1
    rescue StandardError => e
      Rails.logger.warn("[EphemeralitySweepJob] Error reconciling target #{target.slug}: #{e.message}")
    end

    swept_targets
  end
end
