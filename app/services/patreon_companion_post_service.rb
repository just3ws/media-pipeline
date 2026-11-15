# frozen_string_literal: true

require "fileutils"
require "json"
require "yaml"

class PatreonCompanionPostService
  LOCAL_POSTS_DIR = File.join(Dir.home, ".local", "share", "just3ws", "patreon", "posts")
  SITE_POSTS_DIR = File.join(Dir.home, "github.com", "just3ws", "just3ws.github.io", "_data", "patreon_posts")

  class << self
    def generate_post(asset)
      new(asset).generate_post
    end

    def stage_post!(asset, run_id: nil)
      new(asset).stage_post!(run_id: run_id)
    end
  end

  def initialize(asset)
    @asset = asset
    @target = asset.media_target
  end

  def generate_post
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
      "created_at" => Time.current.iso8601,
      "tags" => format_tags,
      "body" => body
    }
  end

  def stage_post!(run_id: nil)
    post = generate_post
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
      "created_at" => post["created_at"],
      "tags" => post["tags"]
    }

    content = "#{frontmatter.to_yaml}---\n\n#{post['body']}\n"
    File.write(primary_path, content)
    File.write(File.join(primary_dir, json_filename), JSON.pretty_generate(post))

    # Only public recordings may have draft copy mirrored to the public site.
    if @asset.privacy == "public" && Dir.exist?(File.dirname(SITE_POSTS_DIR))
      FileUtils.mkdir_p(SITE_POSTS_DIR)
      File.write(File.join(SITE_POSTS_DIR, filename), content)
    end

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

  def format_post_title
    clean_title = @asset.title.to_s.strip
    clean_title.present? ? "[Workbench Note] #{clean_title}" : "[Workbench Note] Video Publication ##{@asset.id}"
  end

  def format_slug
    raw = @asset.title.to_s.downcase.gsub(/[^a-z0-9]+/, "-").gsub(/^-|-$/, "")
    raw.presence || "asset-#{@asset.id}"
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
    lines << "A window into the work between finished pieces for members and supporters."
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
    lines << "Thank you for supporting this work. Explore the community archive and related projects at [just3ws.com](https://www.just3ws.com/), and support their preservation at [Patreon](https://www.patreon.com/just3ws)."
    lines << ""
    lines << "Keep your feedback loops fast, and your code humane."

    lines.join("\n")
  end

  def publish_bus_notification(title, path)
    return unless system("which", "zdots-ctx", out: File::NULL, err: File::NULL)

    message = "Patreon companion post staged for '#{title}': #{path}"
    pid = spawn("zdots-ctx", "bus-publish", "--channel", "general", "--topic", "patreon-post-ready", message,
                out: File::NULL, err: File::NULL)
    Process.detach(pid)
  rescue StandardError => e
    Rails.logger.warn("PatreonCompanionPostService: Bus notification warning: #{e.message}")
  end
end
