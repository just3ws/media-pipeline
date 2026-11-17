# frozen_string_literal: true

require "fileutils"
require "json"
require "yaml"

class PatreonCompanionPostService
  LOCAL_POSTS_DIR = File.join(Dir.home, ".local", "share", "just3ws", "patreon", "posts")
  PUBLICATION_POLICY = {
    "the-sound-above" => { "mode" => "companion_draft", "audience_recommendation" => "paid_members" },
    "errata" => { "mode" => "companion_draft", "audience_recommendation" => "paid_members" },
    "marginalia" => { "mode" => "companion_draft", "audience_recommendation" => "paid_members" },
    "phalanx-duel" => { "mode" => "companion_draft", "audience_recommendation" => "paid_members" },
    "studio-workbench" => { "mode" => "companion_draft", "audience_recommendation" => "paid_members" },
    "ramblin-amblin" => { "mode" => "activity_digest" }
  }.freeze

  class << self
    def generate_post(asset)
      new(asset).generate_post
    end

    def stage_post!(asset, run_id: nil)
      new(asset).stage_post!(run_id: run_id)
    end

    def mark_published!(filename_or_slug, patreon_url: nil)
      base = File.basename(filename_or_slug.to_s)
      raise ArgumentError, "Invalid Patreon draft identifier" if base.blank?

      json_name = base.end_with?(".json") ? base : "#{base}.json"
      path = File.expand_path(File.join(LOCAL_POSTS_DIR, json_name))
      posts_root = File.expand_path(LOCAL_POSTS_DIR)
      raise ArgumentError, "Path outside Patreon posts directory" unless path.start_with?("#{posts_root}/")
      raise ArgumentError, "Patreon draft not found: #{json_name}" unless File.exist?(path)

      data = JSON.parse(File.read(path))
      data["publication_status"] = "published_manually"
      data["status"] = "published"
      data["published_at"] = Time.current.iso8601
      data["patreon_url"] = patreon_url.presence if patreon_url.present?
      File.write(path, JSON.pretty_generate(data))
      data
    end
  end

  def initialize(asset)
    @asset = asset
    @target = asset.media_target
  end

  def generate_post
    policy = publication_policy
    return PostPublishResult::Skipped.new(reason: "Patreon companion drafts are disabled for this series") unless policy&.fetch("mode") == "companion_draft"

    title = format_post_title
    slug = format_slug
    series = @target&.series_name || "Studio Workbench"
    video_url = @asset.video_id.present? ? "https://youtu.be/#{@asset.video_id}" : nil

    body = build_post_body(video_url: video_url, series: series)

    {
      "title" => title,
      "slug" => slug,
      "series" => series,
      "video_id" => @asset.video_id,
      "video_url" => video_url,
      "status" => "staged",
      "publication_status" => "awaiting_manual_publish",
      "publication_method" => "manual",
      "creator_url" => "https://www.patreon.com/just3ws",
      "audience" => "creator_selects",
      "audience_recommendation" => policy.fetch("audience_recommendation"),
      "created_at" => Time.current.iso8601,
      "tags" => format_tags,
      "body" => body
    }
  end

  def stage_post!(run_id: nil)
    post = generate_post
    return post if post.is_a?(PostPublishResult::Skipped)
    filename = "#{Time.current.strftime('%Y-%m-%d')}-#{post['slug']}.md"
    json_filename = "#{Time.current.strftime('%Y-%m-%d')}-#{post['slug']}.json"

    primary_dir = determine_posts_directory
    FileUtils.mkdir_p(primary_dir)
    primary_path = File.join(primary_dir, filename)
    result = PostPublishResult::Staged.new(path: primary_path, post: post)

    frontmatter = {
      "title" => post["title"],
      "series" => post["series"],
      "video_id" => post["video_id"],
      "video_url" => post["video_url"],
      "status" => post["status"],
      "publication_status" => post["publication_status"],
      "publication_method" => post["publication_method"],
      "creator_url" => post["creator_url"],
      "audience" => post["audience"],
      "audience_recommendation" => post["audience_recommendation"],
      "created_at" => post["created_at"],
      "tags" => post["tags"]
    }

    content = "#{frontmatter.to_yaml}---\n\n#{post['body']}\n"
    File.write(primary_path, content)
    File.write(File.join(primary_dir, json_filename), JSON.pretty_generate(post))

    @asset.record_event!("patreon_post_generated", details: {
      "post_title" => post["title"],
      "file_path" => primary_path,
      "publication_status" => post["publication_status"]
    })

    if defined?(PanoramicTrailService)
      PanoramicTrailService.checkpoint!(
        asset: @asset,
        run_id: run_id,
        point_id: "post_publish.patreon",
        stage: "canonical_transcription",
        component: "media-pipeline",
        outcome: "exit",
        details: { "post_title" => post["title"], "file_path" => primary_path }
      )
    end

    publish_bus_notification(post["title"], primary_path)

    result
  end

  private

  def publication_policy
    PUBLICATION_POLICY[@target&.slug]
  end

  def format_post_title
    clean_title = @asset.title.to_s.strip
    prefix = @target&.slug == "the-sound-above" ? "[Sound Above Field Note]" : "[#{@target&.series_name || 'Workbench'} Note]"
    clean_title.present? ? "#{prefix} #{clean_title}" : "#{prefix} Video Publication ##{@asset.id}"
  end

  def format_slug
    raw = @asset.title.to_s.downcase.gsub(/[^a-z0-9]+/, "-").gsub(/^-|-$/, "")
    "asset-#{@asset.id}-#{raw.presence || 'video'}"
  end

  def format_tags
    base = %w[studio-notes]
    if @asset.tags.is_a?(Array)
      (base + @asset.tags.map(&:to_s)).uniq
    else
      base
    end
  end

  def determine_posts_directory
    LOCAL_POSTS_DIR
  rescue StandardError
    Rails.root.join("storage", "patreon_posts").to_s
  end

  def build_post_body(video_url:, series:)
    lines = []

    lines << "# #{format_post_title}"
    lines << ""
    lines << "A companion note for #{series}, prepared as a draft for Mike to review and publish manually."
    lines << ""
    if video_url
      lines << "### Broadcast Recording"
      lines << "- **Watch on YouTube:** #{video_url}"
      lines << "- **Series:** #{series}"
      lines << ""
    end

    lines << "## What This Episode Explores"
    lines << ""
    if @asset.description.present?
      lines << @asset.description.to_s.strip
      lines << ""
    else
      lines << "Watch the recording for this episode's discussion."
      lines << ""
    end

    if @asset.lessons_learned.present?
      lines << "### Tactical Workbench Takeaways"
      lines << ""
      lines << @asset.lessons_learned.to_s.strip
      lines << ""
    end

    lines << "## Join the Conversation"
    lines << ""
    lines << "Thank you for supporting this work. Explore the community archive and related projects at [just3ws.com](https://www.just3ws.com/)."

    lines.join("\n")
  end

  def publish_bus_notification(title, path)
    return unless system("which", "zdots-ctx", out: File::NULL, err: File::NULL)

    message = "Patreon companion draft staged for '#{title}': #{path}"
    pid = spawn("zdots-ctx", "bus-publish", "--channel", "general", "--topic", "patreon-post-ready", message,
                out: File::NULL, err: File::NULL)
    Process.detach(pid)
  rescue StandardError => e
    Rails.logger.warn("PatreonCompanionPostService: Bus notification warning: #{e.message}")
  end
end
