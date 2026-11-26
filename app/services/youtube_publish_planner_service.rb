# frozen_string_literal: true

class YoutubePublishPlannerService
  CAPTION_COST_KEY = "captions_upload"

  class << self
    def call(include_captions: true, target: nil, max_days: 14)
      scope = MediaAsset.includes(:media_target, :editorial_review)
                        .where(status: :enriched)
                        .order(Arel.sql("COALESCE(recorded_at, created_at) ASC, id ASC"))
      scope = scope.joins(:media_target).where(media_targets: { slug: target.to_s }) if target.present?
      candidates = scope.to_a

      unit_cost = publish_unit_cost(include_captions: include_captions)
      daily_budget = YoutubeQuotaService.daily_budget
      daily_upload_limit = YoutubeQuotaService.daily_video_upload_limit
      daily_capacity = [daily_budget / [unit_cost, 1].max, daily_upload_limit].min

      today_remaining_units = YoutubeQuotaService.in_cooldown? ? 0 : YoutubeQuotaService.remaining_units
      today_remaining_uploads = YoutubeQuotaService.in_cooldown? ? 0 : YoutubeQuotaService.remaining_video_upload_calls
      today_capacity = [today_remaining_units / [unit_cost, 1].max, today_remaining_uploads].min

      published_by_target_episode = index_published_episodes(candidates.map(&:media_target_id).uniq)
      guard_service = MediaPublicationGuardService.new

      ready_items = []
      guarded_items = []

      ordered_candidates = order_round_robin(candidates)
      ordered_candidates.each do |asset|
        guard_report = guard_service.call(asset)
        hard_guards = guard_report[:blocking_guards].reject { |g| g[:key] == "quota_wait" }
        ep_key = PipelineInquiryService.episode_key_for(asset)
        prior_video = ep_key ? published_by_target_episode[[asset.media_target_id, ep_key]] : nil

        item = {
          asset_id: asset.id,
          filename: asset.filename,
          title: asset.title.presence || asset.filename,
          target_slug: asset.media_target&.slug,
          series_name: asset.media_target&.series_name,
          episode_key: ep_key,
          estimated_unit_cost: unit_cost,
          supersedes_video_id: prior_video&.video_id,
          supersedes_asset_id: prior_video&.id,
          blocking_guards: hard_guards.map { |g| g[:key] }
        }

        if hard_guards.any?
          guarded_items << item
        else
          ready_items << item
        end
      end

      schedule = build_schedule(
        ready_items,
        today_capacity: today_capacity,
        daily_capacity: [daily_capacity, 1].max,
        unit_cost: unit_cost,
        max_days: max_days
      )

      {
        generated_at: Time.current.iso8601,
        assumptions: {
          include_captions: include_captions,
          unit_cost_per_publish: unit_cost,
          daily_budget: daily_budget,
          daily_upload_limit: daily_upload_limit,
          daily_publish_capacity: daily_capacity,
          today_remaining_units: today_remaining_units,
          today_publish_capacity: today_capacity,
          next_reset_at: YoutubeQuotaService.next_reset_time.iso8601,
          reset_local_display: PipelineConfigService.reset_local_display
        },
        summary: {
          total_enriched: candidates.size,
          ready_to_publish: ready_items.size,
          held_by_guards: guarded_items.size,
          superseded_episodes: ready_items.count { |i| i[:supersedes_video_id].present? },
          days_to_drain: schedule.size,
          by_target: ready_items.group_by { |i| i[:target_slug] }.transform_values(&:size)
        },
        schedule: schedule,
        guarded_assets: guarded_items
      }
    end

    private

    def publish_unit_cost(include_captions:)
      full = PipelineConfigService.publish_unit_cost
      return full if include_captions

      caption_cost = PipelineConfigService.quota_costs[CAPTION_COST_KEY].to_i
      [full - caption_cost, 1].max
    end

    def index_published_episodes(target_ids)
      return {} if target_ids.empty?

      index = {}
      MediaAsset.where(media_target_id: target_ids)
                .where.not(video_id: [nil, ""])
                .order(updated_at: :desc, id: :desc)
                .each do |asset|
        ep_key = PipelineInquiryService.episode_key_for(asset)
        next if ep_key.blank?

        index[[asset.media_target_id, ep_key]] ||= asset
      end
      index
    end

    def order_round_robin(candidates)
      by_target = candidates.group_by { |a| a.media_target&.slug.to_s }
      sequence = PipelineConfigService.playlist_sequence
      ordered_slugs = (sequence + (by_target.keys - sequence)).select { |slug| by_target[slug]&.any? }

      queues = ordered_slugs.to_h { |slug| [slug, by_target[slug].dup] }
      result = []
      loop do
        progressed = false
        ordered_slugs.each do |slug|
          next if queues[slug].empty?

          result << queues[slug].shift
          progressed = true
        end
        break unless progressed
      end
      result
    end

    def build_schedule(ready_items, today_capacity:, daily_capacity:, unit_cost:, max_days:)
      remaining = ready_items.dup
      days = []
      reset_base = YoutubeQuotaService.next_reset_time

      if today_capacity.positive? && remaining.any?
        batch = remaining.shift(today_capacity)
        days << {
          day_offset: 0,
          window_label: "Today (current quota window)",
          starts_at: Time.current.iso8601,
          planned_count: batch.size,
          estimated_units: batch.size * unit_cost,
          items: batch
        }
      end

      day_num = 1
      while remaining.any? && day_num <= max_days
        batch = remaining.shift(daily_capacity)
        window_start = reset_base + (day_num - 1).days
        days << {
          day_offset: day_num,
          window_label: "Day +#{day_num} (#{window_start.strftime('%Y-%m-%d')} after #{PipelineConfigService.reset_local_display})",
          starts_at: window_start.iso8601,
          planned_count: batch.size,
          estimated_units: batch.size * unit_cost,
          items: batch
        }
        day_num += 1
      end

      days
    end
  end
end
