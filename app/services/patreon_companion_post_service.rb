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
      "tier" => "Studio Notes",
      "tier_amount_cents" => 500,
      "status" => "staged",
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

    frontmatter = {
      "title" => post["title"],
      "series" => post["series"],
      "video_id" => post["video_id"],
      "video_url" => post["video_url"],
      "tier" => post["tier"],
      "status" => post["status"],
      "created_at" => post["created_at"],
      "tags" => post["tags"]
    }

    content = "#{frontmatter.to_yaml}---\n\n#{post['body']}\n"
    File.write(primary_path, content)
    File.write(File.join(primary_dir, json_filename), JSON.pretty_generate(post))

    # Mirror to website data directory if accessible
    if Dir.exist?(File.dirname(SITE_POSTS_DIR))
      FileUtils.mkdir_p(SITE_POSTS_DIR)
      File.write(File.join(SITE_POSTS_DIR, filename), content)
    end

    @asset.record_event!("patreon_post_generated", details: {
      "post_title" => post["title"],
      "file_path" => primary_path,
      "tier" => post["tier"]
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

    { status: :staged, path: primary_path, post: post }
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
    base = %w[software-craftsmanship systems-architecture panoramic-view independent-compute studio-notes]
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
      lines << "In this session, we investigate the living mechanics of personal systems, sovereign data, and software architecture."
      lines << ""
    end

    if @asset.lessons_learned.present?
      lines << "### Tactical Workbench Takeaways"
      lines << ""
      lines << @asset.lessons_learned.to_s.strip
      lines << ""
    end

    lines << "## The Panoramic View: Safer AI-Assisted Augmented Development"
    lines << ""
    lines << "Modern AI coding pairs (such as Claude, Gemini, and Antigravity) allow solo practitioners and small engineering teams to build software at unprecedented speed. But speed without explicit cartography is dangerous: without rigid boundaries, language models routinely introduce subtle architectural rot, hallucinated dependencies, and premature abstractions."
    lines << ""
    lines << "The **Panoramic View methodology** makes high-velocity AI collaboration safe by establishing two complementary contexts:"
    lines << ""
    lines << "1. **Internal Context Mapping**: We map the internal code topography into verifiable AST nodes, explicit class seams, and 6-layer domain boundary health audits (from L0 compute silicon and L1 system binaries up to L5 telemetry signals)."
    lines << "2. **External Context Mapping**: We map external business processes into formal BPMN 2.0 lifecycle states, sovereign subprocess call activities, daily quota budgets, and filesystem storage conventions."
    lines << ""
    lines << "By anchoring both the engineer and the AI assistant in the exact same living, verifiable cartography, key business decisions and operational invariants are preserved across every commit. The AI operates at full throttle as a pneumatic tool, while the system cartographer verifies that every joint holds under load."
    lines << ""
    lines << "## Technical Invariants & Forensic Provenance"
    lines << ""
    lines << "- **Execution Substrate:** Apple Silicon M4 Metal GPU acceleration running `whisper-large-v3-turbo` locally in 103 seconds."
    lines << "- **Storage Discipline:** 5-state Maildir queue (`staged/`, `pending/`, `processing/`, `processed/`, `failed/`) with zero permanent local SSD waste."
    lines << "- **Process Cartography:** Sovereign BPMN 2.0 subprocess binding between `media-pipeline` and `ztranscribe` with 1:1 Diagram Interchange (BPMNDI)."
    lines << "- **Digital Sovereignty:** $0 marginal egress cost, complete local privacy, and independent archive care."
    lines << ""
    lines << "## Join the Conversation"
    lines << ""
    lines << "Thank you for supporting this work and making independent engineering research possible. Join our open conversation in the **Hallway Track** chat on Patreon, or read verified transcripts and historical dossiers at [just3ws.com](https://www.just3ws.com/)."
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
