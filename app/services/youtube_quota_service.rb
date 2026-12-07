# frozen_string_literal: true

require "json"
require "fileutils"
require "time"

class YoutubeQuotaService
  COOLDOWN_FILE = PipelineConfigService.cooldown_state_file

  class << self
    def ledger_file
      PipelineConfigService.quota_ledger_file
    end

    def today_key
      Time.now.in_time_zone(PipelineConfigService.reset_timezone).strftime("%Y-%m-%d")
    end

    def current_spent_units
      return 0 unless File.exist?(ledger_file)

      data = JSON.parse(File.read(ledger_file)) rescue {}
      data[today_key].to_i
    end

    def daily_budget
      PipelineConfigService.daily_budget
    end

    def remaining_units
      [daily_budget - current_spent_units, 0].max
    end

    def current_video_upload_calls
      return 0 unless File.exist?(ledger_file)

      data = JSON.parse(File.read(ledger_file)) rescue {}
      data.fetch("_video_upload_calls", {}).fetch(today_key, 0).to_i
    end

    def daily_video_upload_limit
      PipelineConfigService.daily_video_upload_limit
    end

    def remaining_video_upload_calls
      [daily_video_upload_limit - current_video_upload_calls, 0].max
    end

    def record_video_upload_call!
      FileUtils.mkdir_p(File.dirname(ledger_file))
      data = File.exist?(ledger_file) ? (JSON.parse(File.read(ledger_file)) rescue {}) : {}
      data["_video_upload_calls"] ||= {}
      data["_video_upload_calls"][today_key] = current_video_upload_calls + 1
      persist_ledger!(data)
      data["_video_upload_calls"][today_key]
    end

    def record_spend!(units, operation: nil)
      return if units.to_i <= 0

      FileUtils.mkdir_p(File.dirname(ledger_file))
      data = File.exist?(ledger_file) ? (JSON.parse(File.read(ledger_file)) rescue {}) : {}
      key = today_key

      data[key] = (data[key] || 0) + units.to_i
      # Retain only last 14 days in ledger while keeping the upload-call bucket.
      if data.keys.size > 14
        cutoff = (Time.now.in_time_zone(PipelineConfigService.reset_timezone) - 14.days).strftime("%Y-%m-%d")
        data.reject! { |key, _value| key != "_video_upload_calls" && key < cutoff }
        data["_video_upload_calls"]&.reject! { |day, _count| day < cutoff }
      end

      persist_ledger!(data)
      OtelMetricsService.record_quota_spend(
        units: units,
        remaining_units: [daily_budget - data[key].to_i, 0].max,
        operation: operation
      )
      Rails.logger.info("YoutubeQuotaService: Recorded #{units} units for #{operation || 'operation'}. Spent today: #{data[key]}/#{daily_budget}")
      data[key]
    end

    def can_afford?(cost_or_key = :publish, upload_required: true)
      return false if in_cooldown?

      if cost_or_key == :publish && upload_required && remaining_video_upload_calls < 1
        return false
      end

      units_needed = if cost_or_key.is_a?(Numeric)
                       cost_or_key.to_i
      elsif cost_or_key == :publish
                       PipelineConfigService.publish_unit_cost
      else
                       PipelineConfigService.quota_costs[cost_or_key.to_s].to_i
      end

      remaining_units >= units_needed
    end

    def reconcile_today_from_request_log!
      entries = YoutubeRequestLoggerService.read_entries(limit: 1_000_000, days: 2)
      today_entries = entries.select do |entry|
        timestamp = Time.iso8601(entry.fetch("timestamp")) rescue nil
        timestamp&.in_time_zone(PipelineConfigService.reset_timezone)&.strftime("%Y-%m-%d") == today_key
      end
      raise "No current-window YouTube request log entries are available" if today_entries.empty?

      reset_start = Time.now.in_time_zone(PipelineConfigService.reset_timezone).beginning_of_day
      first_request = today_entries.filter_map { |entry| Time.iso8601(entry.fetch("timestamp")) rescue nil }.min
      raise "YouTube request log begins more than 10 minutes after today's quota reset; refusing ledger rewrite" if first_request > reset_start + 10.minutes

      other_units = today_entries.sum do |entry|
        %w[upload_video_chunk upload_video_init].include?(entry["operation"]) ? 0 : entry["quota_cost"].to_i
      end
      upload_calls = today_entries.count do |entry|
        entry["operation"] == "upload_video_init" && entry["status_code"].to_i.positive?
      end
      FileUtils.mkdir_p(File.dirname(ledger_file))
      data = File.exist?(ledger_file) ? (JSON.parse(File.read(ledger_file)) rescue {}) : {}
      previous = {
        other_units: data[today_key].to_i,
        upload_calls: data.fetch("_video_upload_calls", {}).fetch(today_key, 0).to_i
      }
      data[today_key] = other_units
      data["_video_upload_calls"] ||= {}
      data["_video_upload_calls"][today_key] = upload_calls
      persist_ledger!(data)
      { previous: previous, reconciled: { other_units: other_units, upload_calls: upload_calls }, first_request: first_request.iso8601 }
    end

    def next_reset_time
      # YouTube Data API resets daily at 00:00:00 PT (Pacific Time).
      now_pt = Time.now.in_time_zone(PipelineConfigService.reset_timezone)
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

    private

    def persist_ledger!(data)
      File.write(ledger_file, JSON.pretty_generate(data))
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
        next if asset.cancel_requested_at
        latest_event = asset.media_asset_events.order(created_at: :desc, id: :desc).limit(1).pick(:event_type)
        next unless latest_event == "quota_deferred"

        if asset.transcript_text.present? && asset.transcript_vtt.present?
          asset.transition_queue_dir!("enriched")
          asset.update!(status: :enriched, error_message: nil)
          asset.record_event!("quota_unblocked", from_status: "blocked", to_status: "enriched")
        else
          asset.restore_to_pending!
          asset.update!(status: :pending, error_message: nil)
          asset.record_event!("quota_unblocked", from_status: "blocked", to_status: "pending")
        end
        unblocked_count += 1
      end

      # 2. Unblock filesystem Maildir queues (local and cloud)
      unblocked_count += unblock_maildir_queues!

      Rails.logger.info("YoutubeQuotaService: Unblocked #{unblocked_count} assets after quota reset.") if unblocked_count > 0
      unblocked_count
    end

    public :unblock_expired_assets!

    private

    def unblock_maildir_queues!
      count = 0
      PipelineConfigService.unique_intake_roots.each do |root|
        begin
          Dir.glob(File.join(root, "*", "blocked")).each do |blocked_dir|
            target_dir = File.dirname(blocked_dir)
            pending_dir = File.join(target_dir, "pending")
            FileUtils.mkdir_p(pending_dir)

            # Move media and companion files from blocked/ to pending/ only if no active DB hold remains
            Dir.glob(File.join(blocked_dir, "*")).each do |f|
              next if f.end_with?(".blocked.json")

              fname = File.basename(f)
              stem = fname.sub(/\.(?:state\.json|error\.log|blocked\.json|manifest\.json|metadata\.json|card\.md|yml|yaml|json|vtt|txt|prompt|md|jpg|jpeg|png)\z/i, "")
                          .sub(/\.(?:mp4|mov|m4v|mkv)\z/i, "")
              candidate_names = [fname, "#{stem}.mp4", "#{stem}.mov", "#{stem}.m4v", "#{stem}.mkv"].uniq
              lifecycle_hold = MediaAsset.joins(:media_target)
                .where(filename: candidate_names, media_targets: { slug: File.basename(target_dir) })
                .where("media_assets.status IN (?) OR media_assets.cancel_requested_at IS NOT NULL", %w[blocked canceled duplicate])
              next if lifecycle_hold.exists?

              dest = File.join(pending_dir, fname)
              FileUtils.mv(f, dest) unless File.exist?(dest)
              count += 1 if f =~ /\.(mp4|mov|m4v|mkv)\z/i
            end

            # Clean up .blocked.json manifests
            Dir.glob(File.join(blocked_dir, "*.blocked.json")).each { |bf| FileUtils.rm_f(bf) }
          end
        rescue Errno::EPERM, Errno::EACCES, Errno::ENOENT => e
          Rails.logger.debug("[YoutubeQuotaService] Skipping restricted root #{root}: #{e.class}")
        end
      end
      count
    end
  end
end
