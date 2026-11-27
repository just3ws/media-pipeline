# frozen_string_literal: true

require "yaml"

class YoutubePlaylistTaxonomyService
  DESCRIPTIONS_PATH = Rails.root.join("config", "youtube_playlist_descriptions.yml")

  HISTORICAL_SLUGS = %w[marginalia chicago-code-camp].freeze
  HISTORICAL_TITLE_PATTERN = /\b(ugtastic|scna|software craftsmanship|railsconf|goto|windycityrails|chicagowebconf|webvisions|scmc|chicago code camp|marginalia|archive & legacy|off-platform & recovered)\b/i
  FRONT_DOOR_TITLE_PATTERN = /\b(talks, keynotes & guest appearances)\b/i
  PRIVATE_WATCHLIST_IDS = %w[PLIblaQfg874U PLYCKmHMYvC7s].freeze
  PRIVATE_WATCHLIST_PREFIX = "PLgmTADx"

  TIER_LABELS = {
    "public_front_door" => "Public Front-Door Series",
    "historical_archive" => "Historical Archive",
    "private_reference_watchlists" => "Private/Unlisted Reference & Watchlists"
  }.freeze

  class << self
    def call(descriptions_path: DESCRIPTIONS_PATH)
      canonical_descriptions = load_canonical_descriptions(descriptions_path)
      targets = MediaTarget.order(:slug).to_a
      targets_by_playlist = {}
      vault_playlist_ids = {}
      targets.each do |t|
        targets_by_playlist[t.playlist_id] = t if t.playlist_id.present?
        vault_playlist_ids[t.vault_playlist_id] = t if t.vault_playlist_id.present?
      end

      synced_by_id = YoutubePlaylist.all.index_by(&:playlist_id)
      all_playlist_ids = (synced_by_id.keys + targets_by_playlist.keys + vault_playlist_ids.keys + canonical_descriptions.keys).compact.uniq.sort
      videos_by_id = YoutubeVideo.present_on_youtube.index_by(&:video_id)
      canonical_channel_id = YoutubeVideo.where.not(media_asset_id: nil).group(:channel_id).count.max_by { |_, c| c }&.first

      entries = []
      cleanup_actions = []

      all_playlist_ids.each do |pl_id|
        remote = synced_by_id[pl_id]
        target = targets_by_playlist[pl_id]
        vault_for = vault_playlist_ids[pl_id]
        canonical_desc = canonical_descriptions[pl_id]

        tier = classify_tier(pl_id: pl_id, remote: remote, target: target, vault_for: vault_for)
        remote_desc = remote&.description.to_s.strip
        desc_drift = remote.present? && canonical_desc.present? && normalize_text(remote_desc) != normalize_text(canonical_desc)

        expected_privacy = expected_privacy_for(tier: tier, target: target, vault_for: vault_for)
        privacy_drift = if remote.present? && expected_privacy.present? && remote.privacy_status.present?
          if tier == "private_reference_watchlists" && vault_for.blank? && target.blank?
            !%w[private unlisted].include?(remote.privacy_status)
          else
            remote.privacy_status != expected_privacy
          end
        else
          false
        end

        member_ids = Array(remote&.video_ids)
        non_owned_videos = if canonical_channel_id.present? && tier != "private_reference_watchlists" && member_ids.any?
          member_ids.filter_map do |vid|
            yv = videos_by_id[vid]
            next unless yv&.channel_id.present? && yv.channel_id != canonical_channel_id

            { video_id: vid, title: yv.title, channel_id: yv.channel_id }
          end
        else
          []
        end

        if non_owned_videos.any?
          cleanup_actions << {
            action: "remove_non_owned_videos",
            playlist_id: pl_id,
            target_slug: target&.slug,
            video_count: non_owned_videos.size,
            reason: "#{non_owned_videos.size} third-party/non-owned video(s) found inside #{tier} playlist '#{remote&.title}'.",
            estimated_units: non_owned_videos.size * ((PipelineConfigService.quota_costs["playlist_insert"] || 50) + 1),
            suggested_command: "bin/mp playlists remove --from #{pl_id} #{non_owned_videos.map { |v| v[:video_id] }.join(' ')} --apply"
          }
        end

        mismatched_videos = if target && !target.ephemerality_enabled? && target.default_privacy.present? && member_ids.any?
          member_ids.filter_map do |vid|
            yv = videos_by_id[vid]
            next unless yv&.privacy_status.present? && yv.privacy_status != target.default_privacy

            { video_id: vid, title: yv.title, current_privacy: yv.privacy_status, expected_privacy: target.default_privacy }
          end
        else
          []
        end

        if desc_drift
          cleanup_actions << {
            action: "update_playlist_description",
            playlist_id: pl_id,
            target_slug: target&.slug,
            reason: "Remote playlist description differs from config/youtube_playlist_descriptions.yml.",
            estimated_units: PipelineConfigService.quota_costs["playlist_update"] || 50,
            suggested_command: "bin/mp playlists --apply"
          }
        end

        if privacy_drift
          cleanup_actions << {
            action: "reconcile_playlist_privacy",
            playlist_id: pl_id,
            target_slug: target&.slug,
            reason: "Remote playlist privacy is '#{remote.privacy_status}' but expected '#{expected_privacy}'.",
            estimated_units: PipelineConfigService.quota_costs["playlist_update"] || 50,
            suggested_command: "Review and update playlist #{pl_id} privacy to #{expected_privacy}"
          }
        end

        if mismatched_videos.any?
          cleanup_actions << {
            action: "reconcile_member_video_privacy",
            playlist_id: pl_id,
            target_slug: target&.slug,
            video_count: mismatched_videos.size,
            reason: "#{mismatched_videos.size} video(s) in #{target.slug} differ from target default_privacy '#{target.default_privacy}'.",
            estimated_units: mismatched_videos.size * (PipelineConfigService.quota_costs["video_update"] || 50),
            suggested_command: "Inspect #{target.slug} member videos before applying privacy updates"
          }
        end

        entries << {
          playlist_id: pl_id,
          tier: tier,
          tier_label: TIER_LABELS.fetch(tier),
          target_slug: target&.slug,
          vault_for_slug: vault_for&.slug,
          title: remote&.title.presence || target&.series_name || (vault_for ? "#{vault_for.series_name} Vault" : pl_id),
          synced: remote.present?,
          synced_at: remote&.synced_at&.iso8601,
          privacy_status: remote&.privacy_status,
          expected_privacy: expected_privacy,
          item_count: remote ? remote.item_count : 0,
          has_canonical_description: canonical_desc.present?,
          description_drift: desc_drift,
          privacy_drift: privacy_drift,
          non_owned_video_count: non_owned_videos.size,
          non_owned_videos: non_owned_videos.first(10),
          mismatched_video_count: mismatched_videos.size,
          mismatched_videos: mismatched_videos.first(10)
        }
      end

      by_tier = TIER_LABELS.keys.to_h do |tier_key|
        tier_entries = entries.select { |e| e[:tier] == tier_key }
        [tier_key, { label: TIER_LABELS[tier_key], count: tier_entries.size, playlists: tier_entries }]
      end

      {
        generated_at: Time.current.iso8601,
        read_only: true,
        api_units_used: 0,
        approval_required: true,
        summary: {
          total_playlists: entries.size,
          synced_playlists: entries.count { |e| e[:synced] },
          unsynced_playlists: entries.count { |e| !e[:synced] },
          by_tier_counts: by_tier.transform_values { |v| v[:count] },
          description_drift_count: entries.count { |e| e[:description_drift] },
          privacy_drift_count: entries.count { |e| e[:privacy_drift] },
          mismatched_video_total: entries.sum { |e| e[:mismatched_video_count] },
          cleanup_action_count: cleanup_actions.size,
          estimated_cleanup_units: cleanup_actions.sum { |a| a[:estimated_units].to_i }
        },
        tiers: by_tier,
        cleanup_plan: cleanup_actions
      }
    end

    private

    def load_canonical_descriptions(path)
      return {} unless File.file?(path)

      parsed = YAML.safe_load_file(path) || {}
      Hash(parsed["playlists"]).transform_keys(&:to_s).transform_values(&:to_s)
    rescue StandardError
      {}
    end

    def classify_tier(pl_id:, remote:, target:, vault_for:)
      return "private_reference_watchlists" if vault_for.present?
      return "private_reference_watchlists" if PRIVATE_WATCHLIST_IDS.include?(pl_id)
      return "private_reference_watchlists" if target&.test_only?

      if target
        return "historical_archive" if HISTORICAL_SLUGS.include?(target.slug)
        return "public_front_door"
      end

      title = remote&.title.to_s
      return "public_front_door" if title.match?(FRONT_DOOR_TITLE_PATTERN)
      if title.match?(HISTORICAL_TITLE_PATTERN) && remote&.privacy_status != "private"
        return "historical_archive"
      end
      return "private_reference_watchlists" if pl_id.start_with?(PRIVATE_WATCHLIST_PREFIX)
      return "private_reference_watchlists" if %w[private unlisted].include?(remote&.privacy_status)

      "historical_archive"
    end

    def expected_privacy_for(tier:, target:, vault_for:)
      return "private" if vault_for.present?
      return target.default_privacy if target&.default_privacy.present?
      return "private" if tier == "private_reference_watchlists"

      "public"
    end

    def normalize_text(str)
      str.to_s.gsub(/\s+/, " ").strip
    end
  end
end
