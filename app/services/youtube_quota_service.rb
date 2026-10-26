# frozen_string_literal: true

require "json"
require "fileutils"
require "time"

class YoutubeQuotaService
  COOLDOWN_FILE = File.expand_path("~/.local/state/just3ws/youtube_quota_cooldown.json")

  class << self
    def next_reset_time
      # YouTube Data API resets daily at 00:00:00 PT (Pacific Time).
      now_pt = Time.now.in_time_zone("America/Los_Angeles")
      (now_pt + 1.day).beginning_of_day
    end

    def in_cooldown?
      return false unless File.exist?(COOLDOWN_FILE)

      data = JSON.parse(File.read(COOLDOWN_FILE)) rescue {}
      resets_at_str = data["resets_at"] || data["cooldown_resets_at"]
      return false if resets_at_str.blank?

      resets_at = Time.parse(resets_at_str) rescue nil
      return false unless resets_at

      Time.now < resets_at
    end

    def record_cooldown!(reason = "upstream_quota_blocked", diagnostic = nil)
      reset_time = next_reset_time
      FileUtils.mkdir_p(File.dirname(COOLDOWN_FILE))

      payload = {
        "blocked_at" => Time.now.utc.iso8601,
        "reason" => reason,
        "cooldown_resets_at" => "2:00 AM CT (00:00 PT)",
        "resets_at" => reset_time.utc.iso8601,
        "diagnostic" => diagnostic
      }

      File.write(COOLDOWN_FILE, JSON.pretty_generate(payload))
      notify_cooldown!(reason, reset_time)
      reset_time
    end

    def notify_cooldown!(reason, reset_time)
      message = "YouTube Data API quota exceeded (#{reason}). Conveyor paused until #{reset_time.strftime('%H:%M %Z')}."
      system("osascript", "-e", "display notification #{message.inspect} with title \"Media Pipeline: Quota Cooldown\"",
             out: File::NULL, err: File::NULL)
    rescue StandardError
      nil
    end

    def clear_cooldown!
      FileUtils.rm_f(COOLDOWN_FILE) if File.exist?(COOLDOWN_FILE)
    end

    def unblock_expired_assets!
      return 0 if in_cooldown?

      clear_cooldown! if File.exist?(COOLDOWN_FILE)

      unblocked_count = 0

      # 1. Unblock database MediaAsset records in blocked state
      MediaAsset.where(status: :blocked).find_each do |asset|
        asset.update!(status: :pending, error_message: nil)
        asset.record_event!("quota_unblocked", from_status: "blocked", to_status: "pending")
        unblocked_count += 1
      end

      # 2. Unblock filesystem Maildir queues (local and cloud)
      unblocked_count += unblock_maildir_queues!

      Rails.logger.info("YoutubeQuotaService: Unblocked #{unblocked_count} assets after quota reset.") if unblocked_count > 0
      unblocked_count
    end

    private

    def unblock_maildir_queues!
      count = 0
      intake_roots = [
        File.expand_path("~/.local/var/media_intake/whoistechcmty"),
        begin
          Dir.glob(File.expand_path("~/Library/CloudStorage/GoogleDrive-*/My Drive/Media Intake/whoistechcmty")).first
        rescue Errno::EPERM, Errno::EACCES, Errno::ENOENT
          nil
        end
      ].compact.select do |d|
        Dir.exist?(d)
      rescue Errno::EPERM, Errno::EACCES, Errno::ENOENT
        false
      end

      intake_roots.each do |root|
        begin
          Dir.glob(File.join(root, "*", "blocked")).each do |blocked_dir|
            target_dir = File.dirname(blocked_dir)
            pending_dir = File.join(target_dir, "pending")
            FileUtils.mkdir_p(pending_dir)

            # Move media and companion files from blocked/ to pending/
            Dir.glob(File.join(blocked_dir, "*")).each do |f|
              next if f.end_with?(".blocked.json")
              dest = File.join(pending_dir, File.basename(f))
              FileUtils.mv(f, dest) unless File.exist?(dest)
              count += 1 if f =~ /\.(mp4|mov|m4v|mkv)\z/i
            end

            # Clean up .blocked.json manifests
            Dir.glob(File.join(blocked_dir, "*.blocked.json")).each { |bf| FileUtils.rm_f(bf) }
          end
        rescue Errno::EPERM, Errno::EACCES, Errno::ENOENT => e
          Rails.logger.warn("[YoutubeQuotaService] Cannot inspect #{root} due to OS filesystem restrictions: #{e.class}: #{e.message}")
        end
      end
      count
    end
  end
end
