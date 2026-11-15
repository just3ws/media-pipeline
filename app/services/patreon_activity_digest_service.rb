# frozen_string_literal: true

require "fileutils"
require "json"

class PatreonActivityDigestService
  TIMEZONE = "America/Chicago"
  TARGET_SLUG = "ramblin-amblin"
  LOCAL_POSTS_DIR = PatreonCompanionPostService::LOCAL_POSTS_DIR

  class << self
    def stage_monthly!(as_of: Time.current)
      new(as_of: as_of).stage_monthly!
    end
  end

  def initialize(as_of: Time.current)
    @as_of = as_of.in_time_zone(TIMEZONE)
    @period_end = @as_of.beginning_of_month
    @period_start = @period_end - 1.month
  end

  def stage_monthly!
    published_assets = MediaAsset.includes(:media_target)
                                 .where(status: :processed, privacy: "public", media_targets: { slug: TARGET_SLUG })
                                 .where(published_at: @period_start...@period_end)
                                 .where.not(video_id: [nil, ""])
    completion_events = MediaAssetEvent.includes(media_asset: :media_target)
                                        .joins(media_asset: :media_target)
                                        .where(event_type: "completed", created_at: @period_start...@period_end)
                                        .where(media_assets: { status: :processed, privacy: "public" }, media_targets: { slug: TARGET_SLUG })
                                        .where.not(media_assets: { video_id: [nil, ""] })
                                        .order(:created_at)
    @completion_times = completion_events.each_with_object({}) do |event, times|
      times[event.media_asset_id] ||= event.created_at.in_time_zone(TIMEZONE)
    end
    assets = (published_assets.to_a + completion_events.map(&:media_asset)).uniq(&:id)
                       .select { |asset| (time = publication_time(asset)) && (@period_start...@period_end).cover?(time) }
                       .sort_by { |asset| publication_time(asset) }

    return PostPublishResult::Skipped.new(reason: "No public Ramblin' & Amblin' videos in the monthly window") if assets.empty?

    payload = build_payload(assets.to_a)
    FileUtils.mkdir_p(LOCAL_POSTS_DIR)
    File.write(markdown_path, build_markdown(payload))
    File.write(json_path, JSON.pretty_generate(payload))

    Rails.logger.info("Patreon activity digest staged: target=#{TARGET_SLUG} month=#{@period_start.strftime('%Y-%m')} videos=#{payload.fetch('videos').length} publication=manual")
    payload
  end

  private

  def build_payload(assets)
    month_label = @period_start.strftime("%B %Y")
    {
      "title" => "Ramblin' & Amblin' YouTube activity: #{month_label}",
      "slug" => slug,
      "series" => "Ramblin' & Amblin'",
      "status" => "staged",
      "publication_status" => "awaiting_manual_publish",
      "publication_method" => "manual",
      "creator_url" => "https://www.patreon.com/just3ws",
      "audience" => "creator_selects",
      "audience_recommendation" => "public_or_free",
      "period_started_at" => @period_start.iso8601,
      "period_ended_at" => @period_end.iso8601,
      "created_at" => Time.current.iso8601,
      "video_count" => assets.length,
      "videos" => assets.map do |asset|
        {
          "asset_id" => asset.id,
          "title" => asset.title.presence || asset.filename,
          "video_id" => asset.video_id,
          "video_url" => "https://youtu.be/#{asset.video_id}",
          "published_at" => publication_time(asset).iso8601
        }
      end
    }
  end

  def publication_time(asset)
    time = asset.published_at || @completion_times[asset.id]
    time&.in_time_zone(TIMEZONE)
  end

  def build_markdown(payload)
    lines = [
      "---",
      "title: #{payload.fetch('title').to_json}",
      "series: #{payload.fetch('series').to_json}",
      "status: staged",
      "publication_status: awaiting_manual_publish",
      "publication_method: manual",
      "audience: creator_selects",
      "audience_recommendation: public_or_free",
      "creator_url: https://www.patreon.com/just3ws",
      "created_at: #{payload.fetch('created_at')}",
      "video_count: #{payload.fetch('video_count')}",
      "---",
      "",
      "# This month on Ramblin' & Amblin'",
      "",
      "There #{payload.fetch('video_count') == 1 ? 'was' : 'were'} #{payload.fetch('video_count')} new #{payload.fetch('video_count') == 1 ? 'video' : 'videos'} on the YouTube feed during #{payload.fetch('title').split(': ').last}.",
      "",
      "This is a feed activity update. Individual Ramblin' & Amblin' recordings are not posted here automatically.",
      ""
    ]

    payload.fetch("videos").each do |video|
      lines << "- [#{video.fetch('title')}](#{video.fetch('video_url')})"
    end

    lines.concat(["", "Publication is manual. Review the audience setting before publishing.", ""])
    lines.join("\n")
  end

  def markdown_path
    File.join(LOCAL_POSTS_DIR, "#{slug}.md")
  end

  def json_path
    File.join(LOCAL_POSTS_DIR, "#{slug}.json")
  end

  def slug
    "ramblin-amblin-activity-#{@period_start.strftime('%Y-%m')}"
  end
end
