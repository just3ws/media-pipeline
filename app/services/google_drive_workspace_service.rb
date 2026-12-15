# frozen_string_literal: true

require "cgi"
require "fileutils"
require "json"
require "open3"
require "yaml"

# Coordinates local Apple FileProvider and remote Google Drive v3 / Google Docs v1 /
# Google Sheets v4 workspace cohesion, mobile review/share dossiers, NotebookLM
# corpus anthologies, and settled local SSD block eviction.
class GoogleDriveWorkspaceService
  VIDEO_EXTENSIONS = %w[.mp4 .mov .m4v .mkv].freeze
  EXTERNAL_ARCHIVE_MEDIA_EXTENSIONS = %w[.mp4 .mov .m4v .mkv .m4a .webm .wav].freeze
  EXTERNAL_ARCHIVE_DIR_NAME = "_external_archive"
  COCKPIT_FOLDER_NAME = "00 - Media Pipeline Cockpit"
  NOTEBOOKLM_DIR_NAME = "_notebooklm_corpus"

  QUEUE_FOLDER_COLORS = {
    "staged" => "#f6bf26",
    "hydrating" => "#4285f4",
    "pending" => "#33b679",
    "processing" => "#039be5",
    "enriched" => "#00897b",
    "blocked" => "#f4511e",
    "failed" => "#d50000",
    "corrupt" => "#8e24aa",
    "processed" => "#0b8043"
  }.freeze

  STATUS_TO_QUEUE_DIR = {
    "staged" => "staged",
    "hydrating" => "hydrating",
    "pending" => "pending",
    "processing" => "processing",
    "enriching" => "processing",
    "enriched" => "enriched",
    "publishing" => "enriched",
    "uploaded" => "enriched",
    "blocked" => "blocked",
    "failed" => "failed",
    "duplicate" => "duplicates",
    "canceled" => "canceled"
  }.freeze

  def initialize(base_dir: PipelineConfigService.archive_base, drive_client: GoogleDriveClient.new)
    @base_dir = File.expand_path(base_dir.to_s)
    @drive_client = drive_client
  end

  def audit
    series_reports = {}
    total_allocated_bytes = 0
    total_logical_bytes = 0
    non_dataless_count = 0
    drift_items = []
    orphan_sidecars = []

    target_by_slug = MediaTarget.all.index_by(&:slug)
    series_dirs.each do |series_dir|
      slug = File.basename(series_dir)
      target = target_by_slug[slug]
      queues = {}

      (PipelineConfigService::REQUIRED_QUEUES + %w[duplicates canceled]).uniq.each do |q|
        qdir = File.join(series_dir, q)
        exists = File.directory?(qdir)
        files = exists ? list_regular_files(qdir) : []
        videos = files.select { |f| video_file?(f) }
        sidecars = files - videos
        allocated = files.sum { |f| allocated_bytes(f) }
        logical = files.sum { |f| (File.size(f) rescue 0) }
        non_dl = files.count { |f| allocated_bytes(f).positive? }

        total_allocated_bytes += allocated
        total_logical_bytes += logical
        non_dataless_count += non_dl

        unless %w[processed duplicates canceled].include?(q)
          videos.each do |vpath|
            fname = File.basename(vpath)
            asset = target ? MediaAsset.find_by(media_target: target, filename: fname) : nil
            expected_q = asset ? STATUS_TO_QUEUE_DIR[asset.status] : q
            if asset && expected_q && expected_q != q
              drift_items << {
                asset_id: asset.id,
                target_slug: slug,
                filename: fname,
                db_status: asset.status,
                current_dir: q,
                expected_dir: expected_q,
                path: vpath
              }
            end
          end

          video_stems = videos.map { |v| File.basename(v, ".*") }.to_set
          video_names = videos.map { |v| File.basename(v) }.to_set
          sidecars.each do |spath|
            sname = File.basename(spath)
            next if %w[README.md index.html STATUS.md].include?(sname) || sname.end_with?(".card.md")

            stem = derive_sidecar_stem(sname)
            unless video_stems.include?(stem) || video_names.include?(stem)
              orphan_sidecars << { target_slug: slug, queue: q, filename: sname, stem: stem, path: spath }
            end
          end
        end

        queues[q] = {
          exists: exists,
          video_count: videos.size,
          sidecar_count: sidecars.size,
          allocated_bytes: allocated,
          logical_bytes: logical,
          non_dataless_count: non_dl
        }
      end

      series_reports[slug] = {
        target_id: target&.id,
        queues: queues
      }
    end

    {
      base_dir: @base_dir,
      unique_intake_roots: PipelineConfigService.unique_intake_roots,
      oauth_authenticated: @drive_client.authenticated?,
      oauth_drive_authorized: @drive_client.drive_authorized?,
      oauth_credentials_source: @drive_client.credentials_source_path,
      total_allocated_mb: (total_allocated_bytes / 1_048_576.0).round(2),
      total_logical_mb: (total_logical_bytes / 1_048_576.0).round(2),
      non_dataless_files_count: non_dataless_count,
      drift_count: drift_items.size,
      drift_items: drift_items,
      orphan_sidecars_count: orphan_sidecars.size,
      orphan_sidecars: orphan_sidecars,
      stray_root_videos: discover_stray_root_videos,
      series: series_reports
    }
  end

  def reconcile_filesystem!(adopt_strays: false, dry_run: false)
    actions = {
      created_dirs: [],
      relocated_assets: [],
      relocated_sidecars: [],
      removed_orphan_sidecars: [],
      adopted_strays: []
    }

    return actions unless File.directory?(@base_dir)

    # 1. Ensure top-level Quick-Drop staged/ and _notebooklm_corpus/ plus per-series REQUIRED_QUEUES exist
    top_dirs = [
      File.join(@base_dir, "staged"),
      File.join(@base_dir, NOTEBOOKLM_DIR_NAME),
      File.join(@base_dir, "00-mobile-cockpit")
    ]
    MediaTarget.find_each do |target|
      PipelineConfigService::REQUIRED_QUEUES.each do |q|
        top_dirs << File.join(@base_dir, target.slug, q)
      end
    end

    top_dirs.uniq.each do |d|
      next if File.directory?(d)

      actions[:created_dirs] << d
      FileUtils.mkdir_p(d) unless dry_run
    end

    # 2. Reconcile misplaced video masters against PostgreSQL MediaAsset state
    report = audit
    report[:drift_items].each do |item|
      asset = MediaAsset.find_by(id: item[:asset_id])
      next unless asset && File.exist?(item[:path])

      series_dir = File.join(@base_dir, item[:target_slug])
      dest_dir = File.join(series_dir, item[:expected_dir])
      dest_path = File.join(dest_dir, item[:filename])

      actions[:relocated_assets] << {
        asset_id: asset.id,
        filename: item[:filename],
        from: item[:current_dir],
        to: item[:expected_dir]
      }

      next if dry_run

      FileUtils.mkdir_p(dest_dir)
      if File.expand_path(asset.file_path.to_s) != File.expand_path(item[:path])
        asset.update_column(:file_path, item[:path])
      end
      if File.exist?(dest_path) && File.expand_path(dest_path) != File.expand_path(item[:path])
        if (File.size(dest_path) rescue -1) == (File.size(item[:path]) rescue -2)
          FileUtils.rm_f(item[:path])
          asset.update_column(:file_path, dest_path)
        end
      else
        asset.transition_queue_dir!(item[:expected_dir])
      end
    end

    # 3. Sweep orphaned sidecars to their matching video's current folder (or _orphan_sidecars/)
    post_move_report = dry_run ? report : audit
    post_move_report[:orphan_sidecars].each do |sidecar|
      spath = sidecar[:path]
      next unless File.exist?(spath)

      series_dir = File.join(@base_dir, sidecar[:target_slug])
      target = MediaTarget.find_by(slug: sidecar[:target_slug])
      matching_asset = find_matching_asset_for_stem(target, sidecar[:stem])
      dest_dir = if matching_asset && matching_asset.file_path.present? && File.exist?(matching_asset.file_path)
                   File.dirname(matching_asset.file_path)
      else
                   matching_video = Dir.glob(File.join(series_dir, "**", "#{sidecar[:stem]}.{mp4,mov,m4v,mkv}")).first
                   matching_video ? File.dirname(matching_video) : nil
      end

      if dest_dir && File.expand_path(dest_dir) != File.expand_path(File.dirname(spath))
        dest_sidecar = File.join(dest_dir, sidecar[:filename])
        actions[:relocated_sidecars] << { filename: sidecar[:filename], from: sidecar[:queue], to: File.basename(dest_dir) }
        unless dry_run
          if File.exist?(dest_sidecar)
            FileUtils.rm_f(spath)
          else
            FileUtils.mv(spath, dest_sidecar)
          end
        end
      else
        # Sidecar belongs to a deleted/superseded draft or old error log with no remaining video
        actions[:removed_orphan_sidecars] << { filename: sidecar[:filename], from: "#{sidecar[:target_slug]}/#{sidecar[:queue]}" }
        unless dry_run
          archive_dir = File.join(series_dir, "canceled")
          FileUtils.mkdir_p(archive_dir)
          FileUtils.mv(spath, File.join(archive_dir, sidecar[:filename]))
        end
      end
    end

    # 4. Optionally adopt stray My Drive root videos (e.g. VID_20261116_063721.mp4) into ramblin-amblin/staged/
    if adopt_strays
      discover_stray_root_videos.each do |stray|
        dest_dir = File.join(@base_dir, "ramblin-amblin", "staged")
        dest_path = File.join(dest_dir, stray[:filename])
        next if File.exist?(dest_path)

        actions[:adopted_strays] << { filename: stray[:filename], from: stray[:path], to: dest_path }
        unless dry_run
          FileUtils.mkdir_p(dest_dir)
          FileUtils.mv(stray[:path], dest_path)
        end
      end
    end

    actions
  end

  def export_companion_cards_and_cockpit!(recent_processed_limit: 25)
    return { cards_written: 0, anthologies_written: 0 } unless File.directory?(@base_dir)

    cards_written = 0
    active_assets = MediaAsset.includes(:media_target, :editorial_review)
                              .where(status: %w[blocked enriched pending hydrating processing failed])
                              .order(updated_at: :desc)
    recent_processed = MediaAsset.includes(:media_target, :editorial_review)
                                 .where(status: :processed)
                                 .order(published_at: :desc, updated_at: :desc)
                                 .limit(recent_processed_limit)

    (active_assets.to_a + recent_processed.to_a).uniq(&:id).each do |asset|
      card_path = write_asset_companion_card!(asset)
      cards_written += 1 if card_path
    end

    cockpit_paths = write_channel_cockpit_guides!
    anthologies = write_notebooklm_anthologies!

    {
      cards_written: cards_written,
      cockpit_readme: cockpit_paths[:readme],
      cockpit_html: cockpit_paths[:html],
      anthologies_written: anthologies.size,
      anthology_paths: anthologies
    }
  end

  def write_asset_companion_card!(asset)
    return nil unless asset.file_path.present?

    dir = File.dirname(asset.file_path)
    return nil unless File.directory?(dir)

    stem = File.basename(asset.filename.presence || asset.file_path, ".*")
    card_path = File.join(dir, "#{stem}.card.md")
    write_cloud_file(card_path, build_asset_card_markdown(asset))
    card_path
  rescue StandardError => e
    Rails.logger.warn("GoogleDriveWorkspaceService#write_asset_companion_card! error for ##{asset.id}: #{e.message}") if defined?(Rails)
    nil
  end

  def evict_settled_local_blocks!(all_queues: false, dry_run: false)
    evicted = []
    skipped = []
    errors = []

    target_queues = all_queues ? (PipelineConfigService::REQUIRED_QUEUES + %w[duplicates canceled]).uniq : %w[processed duplicates canceled]

    series_dirs.each do |series_dir|
      target_queues.each do |q|
        qdir = File.join(series_dir, q)
        next unless File.directory?(qdir)

        list_regular_files(qdir).each do |fpath|
          alloc = allocated_bytes(fpath)
          next unless alloc.positive?

          # Only evict files over 64 KB that are not currently in flight
          if alloc < 65_536
            skipped << { path: fpath, reason: "small_metadata_file", allocated_bytes: alloc }
            next
          end

          if dry_run
            evicted << { path: fpath, reclaimed_bytes: alloc, dry_run: true }
            next
          end

          if evict_file_provider_item(fpath)
            post_alloc = allocated_bytes(fpath)
            reclaimed = [alloc - post_alloc, 0].max
            evicted << { path: fpath, reclaimed_bytes: reclaimed.positive? ? reclaimed : alloc, dry_run: false }
          else
            errors << { path: fpath, allocated_bytes: alloc }
          end
        end
      end
    end

    # Also evict settled large media files in _external_archive (e.g., concert supercuts & bundles)
    # strictly gated on FileProvider confirming isUploaded = 1 and isUploading = 0.
    ext_dir = File.join(@base_dir, EXTERNAL_ARCHIVE_DIR_NAME)
    if File.directory?(ext_dir)
      list_regular_files(ext_dir).each do |fpath|
        next unless EXTERNAL_ARCHIVE_MEDIA_EXTENSIONS.include?(File.extname(fpath).downcase)

        alloc = allocated_bytes(fpath)
        next unless alloc >= 1_048_576

        unless file_provider_uploaded?(fpath)
          skipped << { path: fpath, reason: "upload_in_flight_or_unconfirmed", allocated_bytes: alloc }
          next
        end

        if dry_run
          evicted << { path: fpath, reclaimed_bytes: alloc, dry_run: true }
          next
        end

        if evict_file_provider_item(fpath)
          post_alloc = allocated_bytes(fpath)
          reclaimed = [alloc - post_alloc, 0].max
          evicted << { path: fpath, reclaimed_bytes: reclaimed.positive? ? reclaimed : alloc, dry_run: false }
        else
          errors << { path: fpath, allocated_bytes: alloc }
        end
      end
    end

    {
      evicted_count: evicted.size,
      reclaimed_mb: (evicted.sum { |e| e[:reclaimed_bytes] } / 1_048_576.0).round(2),
      evicted: evicted,
      skipped_count: skipped.size,
      errors: errors
    }
  end

  def sync_cloud_workspace!(limit: 30, poll_mutations: true)
    local_sync = export_companion_cards_and_cockpit!
    unless @drive_client.drive_authorized?
      return {
        status: "local_only",
        message: "Local FileProvider cards, mobile HTML/Markdown cockpit, and NotebookLM anthologies updated. Run 'mp drive auth' to enable Google Drive v3 / Docs v1 / Sheets v4 API sync.",
        local_sync: local_sync
      }
    end

    about_info = @drive_client.about
    unless about_info
      return {
        status: "gcp_api_disabled",
        message: "OAuth token is authorized, but Google Drive / Docs / Sheets APIs are not yet enabled in GCP project 31065593326. Enable drive.googleapis.com, docs.googleapis.com, and sheets.googleapis.com in Google Cloud Console, then re-run 'mp drive sync'.",
        local_sync: local_sync
      }
    end

    cockpit_folder = @drive_client.find_or_create_folder(
      name: COCKPIT_FOLDER_NAME,
      folder_color_rgb: "#00897b",
      description: "Media Pipeline Mobile & Desktop Command Center (Live Docs, Sheets, and Dynamic Shortcuts)"
    )
    cockpit_folder_id = cockpit_folder && cockpit_folder["id"]

    # 1. Upsert Master Multi-Tab / Pageless Live Cockpit Google Doc
    cockpit_doc = if cockpit_folder_id
                    @drive_client.upsert_google_doc(
                      title: "Media Pipeline Live Cockpit",
                      html_content: build_channel_cockpit_html,
                      parent_id: cockpit_folder_id,
                      app_properties: { "mp_doc_kind" => "live_cockpit" },
                      description: "Live Media Pipeline Queue Pulse, Holds, Share Deck, and YouTube Quota Status"
                    )
    end

    # 2. Upsert 2-Way Media Pipeline Command Sheet
    command_sheet = if cockpit_folder_id
                      @drive_client.upsert_command_sheet(
                        title: "Media Pipeline Command Sheet",
                        parent_id: cockpit_folder_id,
                        rows: build_command_sheet_rows
                      )
    end

    # 3. Enrich active & recent Drive video files with indexableText (full transcript search) & appProperties
    enriched_drive_files = 0
    assets = MediaAsset.includes(:media_target)
                       .where(status: %w[blocked enriched processed])
                       .order(updated_at: :desc)
                       .limit(limit)
    assets.each do |asset|
      escaped = asset.filename.to_s.gsub("'", "\\\\'")
      matches = @drive_client.list_files(query: "name = '#{escaped}' and mimeType contains 'video/'", page_size: 3)
      drive_file = matches.find { |m| m["id"] && m["source"] != "local_cloud_storage" }
      next unless drive_file

      indexable = [
        asset.title,
        asset.media_target&.series_name,
        Array(asset.tags).join(" "),
        asset.lessons_learned,
        asset.transcript_text
      ].compact.join("\n\n")

      desc = [
        "Title: #{asset.title.presence || asset.filename}",
        "Series: #{asset.media_target&.series_name} (Asset ##{asset.id} | Status: #{asset.status})",
        (asset.video_id.present? ? "YouTube: https://youtu.be/#{asset.video_id}" : nil),
        (asset.error_message.present? ? "Hold/Notice: #{asset.error_message}" : nil),
        (asset.social_copy.present? ? "Social Copy: #{asset.social_copy}" : nil)
      ].compact.join("\n")

      props = {
        "mp_asset_id" => asset.id.to_s,
        "mp_status" => asset.status.to_s,
        "mp_target" => asset.media_target&.slug.to_s,
        "mp_video_id" => asset.video_id.to_s,
        "mp_privacy" => asset.privacy.to_s,
        "mp_tone" => asset.emotional_tone.to_s,
        "mp_sha256" => asset.content_sha256.to_s[0, 24]
      }

      updated = @drive_client.update_file_metadata(
        drive_file["id"],
        description: desc,
        app_properties: props,
        indexable_text: indexable
      )
      enriched_drive_files += 1 if updated
    end

    # 4. Poll inbound mutations from Command Sheet or Doc comments if requested
    mutations_applied = poll_mutations && command_sheet ? poll_command_sheet_mutations!(command_sheet["id"]) : []

    {
      status: "cloud_synced",
      cockpit_folder_id: cockpit_folder_id,
      cockpit_doc_url: cockpit_doc && cockpit_doc["webViewLink"],
      command_sheet_url: command_sheet && command_sheet["webViewLink"],
      enriched_drive_files: enriched_drive_files,
      mutations_applied: mutations_applied,
      local_sync: local_sync
    }
  end

  def poll_command_sheet_mutations!(spreadsheet_id)
    rows = @drive_client.get_spreadsheet_values(spreadsheet_id, "A2:J200")
    applied = []

    rows.each do |row|
      asset_id_str, _series, _filename, new_title, new_privacy, evergreen_val, action_cmd = row
      next unless asset_id_str.to_s.match?(/\A\d+\z/)

      asset = MediaAsset.find_by(id: asset_id_str.to_i)
      next unless asset

      changed = false
      if new_title.present? && new_title.strip != asset.title.to_s.strip && new_title.strip.length <= 100
        asset.update!(title: new_title.strip)
        asset.record_version_snapshot(source: "gsheet_command_center")
        changed = true
      end

      if %w[private unlisted public].include?(new_privacy.to_s.strip.downcase) && new_privacy.to_s.strip.downcase != asset.privacy.to_s
        asset.update_privacy!(new_privacy.to_s.strip.downcase, sync_remote: false)
        changed = true
      end

      if %w[true yes 1].include?(evergreen_val.to_s.strip.downcase) && !asset.evergreen? && !asset.evergreen_candidate?
        asset.toggle_evergreen!(true, sync_remote: false)
        changed = true
      end

      cmd = action_cmd.to_s.strip.downcase
      case cmd
      when "approve_title"
        if asset.approve_title_review!(source: "gsheet_mobile")
          applied << { asset_id: asset.id, action: "approve_title" }
        end
      when "approve_all", "approve_editorial"
        review_attrs = {
          recording_quality: "complete",
          consent_status: "confirmed",
          rights_status: "cleared",
          sensitive_content_status: "cleared",
          metadata_approved: true,
          decision: "publish",
          rationale: "Approved via Google Workspace Command Sheet"
        }
        asset.approve_title_review!(source: "gsheet_mobile")
        asset.complete_editorial_review!(review_attrs, reviewer: "mike@just3ws.com (Google Sheet)")
        applied << { asset_id: asset.id, action: "approve_editorial" }
      when "cancel"
        asset.cancel_by_operator!(source: "gsheet_mobile", reason: "operator_sheet_cancel")
        applied << { asset_id: asset.id, action: "cancel" }
      end

      applied << { asset_id: asset.id, action: "metadata_updated" } if changed && cmd.empty?
    end

    applied
  rescue StandardError => e
    Rails.logger.warn("GoogleDriveWorkspaceService#poll_command_sheet_mutations! error: #{e.message}") if defined?(Rails)
    []
  end

  def build_asset_card_markdown(asset)
    target = asset.media_target
    yt_url = asset.video_id.present? ? "https://youtu.be/#{asset.video_id}" : "(Pending YouTube upload)"
    playlist_url = target&.playlist_id.present? ? "https://www.youtube.com/playlist?list=#{target.playlist_id}" : "n/a"
    article_url = asset.sidecar_data.to_h.dig("episode_release", "article_url")
    title_review_status = asset.sidecar_data.to_h.dig("title_review", "status") || "cleared"
    ed_review = asset.editorial_review

    lines = [
      "# #{asset.title.presence || asset.filename}",
      "",
      "- **Asset ID:** `##{asset.id}` | **Status:** `#{asset.status.upcase}`",
      "- **Series:** #{target&.series_name || target&.slug} (`#{target&.slug}`)",
      "- **Video File:** `#{asset.filename}` (#{asset.human_size})",
      "- **Recorded:** #{asset.recorded_at&.strftime('%Y-%m-%d %H:%M %Z') || 'Unknown'}",
      "- **YouTube Link:** #{yt_url}",
      "- **Series Playlist:** #{playlist_url}"
    ]
    lines << "- **Companion Article:** #{article_url}" if article_url.present?
    lines << "- **Hold / Notice:** #{asset.error_message}" if asset.error_message.present?

    lines += [
      "",
      "## Review & Governance Gate Status",
      "",
      "| Gate | Status | Details |",
      "| :--- | :--- | :--- |",
      "| **Privacy** | `#{asset.privacy.presence || target&.default_privacy || 'unlisted'}` | Evergreen: `#{asset.evergreen? || asset.evergreen_candidate?}` |",
      "| **Title Review** | `#{title_review_status}` | #{asset.sidecar_data.to_h.dig('title_review', 'reason') || 'Ready'} |",
      "| **Editorial Review** | `#{ed_review&.decision || (asset.editorial_review_required? ? 'pending_review' : 'not_required')}` | Reviewer: `#{ed_review&.reviewer || 'pending'}` |",
      "| **Affective Tone** | `#{asset.emotional_tone}` | Mindfulness Flag: `#{asset.mindfulness_flag?}` (Insight: #{asset.insight_score}, Frustration: #{asset.frustration_score}) |",
      "",
      "## Mobile Quick-Share Copy (Tap & Copy on Phone)",
      "",
      "### LinkedIn / Mastodon Social Copy",
      "```text",
      (asset.social_copy.presence || "#{asset.title.presence || asset.filename}\n#{yt_url}").strip,
      "```",
      "",
      "### Suggested YouTube Pinned Comment",
      "```text",
      (asset.suggested_pinned_comment.presence || asset.lessons_learned.presence || "What stood out to you in this episode?").strip,
      "```",
      "",
      "### YouTube Description",
      "```text",
      (asset.description.presence || "(No description generated yet)").strip,
      "```"
    ]

    if asset.lessons_learned.present?
      lines += [
        "",
        "## Key Takeaways & Lessons Learned",
        "",
        asset.lessons_learned.strip
      ]
    end

    if asset.transcript_text.present?
      lines += [
        "",
        "## Full Spoken Transcript",
        "",
        asset.transcript_text.strip
      ]
    end

    lines.join("\n") + "\n"
  end

  def build_channel_cockpit_markdown
    status = PipelineStatusService.payload
    queues = status[:queues]
    quota = status[:quota]
    blocked_assets = MediaAsset.includes(:media_target).where(status: :blocked).order(updated_at: :desc)
    enriched_assets = MediaAsset.includes(:media_target).where(status: :enriched).order(updated_at: :desc)
    recent_processed = MediaAsset.includes(:media_target).where(status: :processed).order(published_at: :desc, updated_at: :desc).limit(15)
    staged_items = status.dig(:queue_items, :staged) || []

    quota_state = (quota[:in_cooldown] || quota[:remaining_units].to_i <= 0) ? "EXHAUSTED (Resets at 02:00 CT)" : "READY"

    lines = [
      "# Media Pipeline Live Cockpit (@just3ws-mike)",
      "",
      "**Updated:** #{Time.current.strftime('%Y-%m-%d %H:%M:%S %Z')}  ",
      "**YouTube Quota:** `#{quota_state}` (`#{quota[:spent_today]}/#{quota[:daily_budget]}` units; `#{quota[:video_insert_calls_used]}/#{quota[:video_insert_daily_limit]}` uploads)  ",
      "**Local Cockpit:** #{PipelineConfigService.public_url}",
      "",
      "## 1. Queue Summary",
      "",
      "| Staged | Hydrating | Pending | Processing | Enriched | Blocked | Failed | Processed |",
      "| :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: |",
      "| **#{queues[:staged]}** | **#{queues[:hydrating]}** | **#{queues[:pending]}** | **#{queues[:processing]}** | **#{queues[:enriched]}** | **#{queues[:blocked]}** | **#{queues[:failed]}** | **#{queues[:processed]}** |",
      "",
      "## 2. Mobile Quick-Drop Folders",
      "",
      "- **Unassigned Quick-Drop Inbox:** `just3ws-mike/staged/`",
      "- **Ramblin' & Amblin' Drop:** `just3ws-mike/ramblin-amblin/staged/`",
      "- **Studio Workbench Drop:** `just3ws-mike/studio-workbench/staged/`",
      "- **NotebookLM & Gemini Corpus:** `just3ws-mike/_notebooklm_corpus/`",
      ""
    ]

    lines << "## 3. Blocked Assets Awaiting Review (#{blocked_assets.size})"
    lines << ""
    if blocked_assets.empty?
      lines << "_No blocked assets requiring review._"
    else
      lines << "| ID | Series | Title / Filename | Hold Reason |"
      lines << "| :--- | :--- | :--- | :--- |"
      blocked_assets.each do |a|
        label = a.title.presence || a.filename
        lines << "| `##{a.id}` | `#{a.media_target&.slug}` | **#{label.to_s.tr('|', '/')}** (`#{a.filename}`) | #{a.error_message.to_s.tr('|', '/')} |"
      end
    end
    lines << ""

    lines << "## 4. Enriched & Quota-Ready Queue (#{enriched_assets.size})"
    lines << ""
    if enriched_assets.empty?
      lines << "_No assets currently waiting in enriched/._"
    else
      enriched_assets.each do |a|
        lines << "- `##{a.id}` [#{a.media_target&.slug}] **#{a.title.presence || a.filename}** (`#{a.filename}`)"
      end
    end
    lines << ""

    lines << "## 5. Staged Airlock Candidates (#{staged_items.size})"
    lines << ""
    if staged_items.empty?
      lines << "_No unpromoted files in staged/._"
    else
      staged_items.first(20).each do |item|
        lines << "- `[#{item[:target_slug]}]` `#{item[:filename]}` (#{item[:size_formatted]}, recorded #{item[:recorded_date_formatted] || 'unknown'})"
      end
    end
    lines << ""

    lines << "## 6. Share Deck: 15 Latest Published Videos"
    lines << ""
    recent_processed.each do |a|
      yt = a.video_id.present? ? "https://youtu.be/#{a.video_id}" : "n/a"
      lines << "### `##{a.id}` #{a.title.presence || a.filename} (`#{a.media_target&.slug}`)"
      lines << "- **YouTube:** #{yt} | **Privacy:** `#{a.privacy}` | **Published:** #{a.published_at&.strftime('%Y-%m-%d %H:%M') || a.updated_at.strftime('%Y-%m-%d')}"
      if a.social_copy.present?
        lines << "- **Social Copy:** `#{a.social_copy.to_s.tr("\n", ' ').strip}`"
      end
      lines << ""
    end

    lines.join("\n") + "\n"
  end

  def build_channel_cockpit_html
    status = PipelineStatusService.payload
    queues = status[:queues]
    quota = status[:quota]
    blocked_assets = MediaAsset.includes(:media_target).where(status: :blocked).order(updated_at: :desc)
    recent_processed = MediaAsset.includes(:media_target).where(status: :processed).order(published_at: :desc, updated_at: :desc).limit(15)
    staged_items = status.dig(:queue_items, :staged) || []
    quota_state = (quota[:in_cooldown] || quota[:remaining_units].to_i <= 0) ? "EXHAUSTED (Resets 02:00 CT)" : "READY"

    blocked_rows = blocked_assets.map do |a|
      "<li><strong>##{a.id} [#{CGI.escapeHTML(a.media_target&.slug.to_s)}]</strong> #{CGI.escapeHTML(a.title.presence || a.filename)}<br>" \
      "<span class=\"small\">File: <code>#{CGI.escapeHTML(a.filename.to_s)}</code> | Hold: #{CGI.escapeHTML(a.error_message.to_s)}</span></li>"
    end.join("\n")

    share_cards = recent_processed.map do |a|
      yt = a.video_id.present? ? "https://youtu.be/#{CGI.escapeHTML(a.video_id)}" : "#"
      social = CGI.escapeHTML((a.social_copy.presence || "#{a.title} #{yt}").to_s)
      "<div class=\"card\"><h3>##{a.id} #{CGI.escapeHTML(a.title.presence || a.filename)}</h3>" \
      "<p class=\"small\">Series: <strong>#{CGI.escapeHTML(a.media_target&.series_name.to_s)}</strong> | Privacy: <code>#{CGI.escapeHTML(a.privacy.to_s)}</code></p>" \
      "<p><a class=\"button primary\" href=\"#{yt}\">Watch / Share on YouTube (#{CGI.escapeHTML(a.video_id.to_s)})</a></p>" \
      "<pre style=\"white-space:pre-wrap;background:#f4f1e9;padding:10px;border-radius:8px;font-size:.88rem\">#{social}</pre></div>"
    end.join("\n")

    staged_rows = staged_items.first(20).map do |item|
      "<li><code>[#{CGI.escapeHTML(item[:target_slug].to_s)}]</code> <strong>#{CGI.escapeHTML(item[:filename].to_s)}</strong> (#{CGI.escapeHTML(item[:size_formatted].to_s)})</li>"
    end.join("\n")

    <<~HTML
      <!doctype html>
      <html lang="en">
      <head>
      <meta charset="utf-8">
      <meta name="viewport" content="width=device-width, initial-scale=1">
      <meta name="theme-color" content="#142827">
      <title>Media Pipeline Mobile Cockpit - @just3ws-mike</title>
      <style>
      :root{color-scheme:light;--ink:#182321;--muted:#52615c;--paper:#f4f1e9;--card:#fffdf8;--teal:#0d655e;--line:#d6ddd4;--gold:#bd7e24}
      *{box-sizing:border-box}html{scroll-behavior:smooth}body{margin:0;background:var(--paper);color:var(--ink);font:16px/1.6 system-ui,-apple-system,"Segoe UI",sans-serif}
      main{max-width:820px;margin:auto;padding:18px 14px 56px}header{padding:22px 18px;background:#142827;color:#fff;border-radius:16px;margin:6px 0 18px}
      header .eyebrow{font-size:.78rem;letter-spacing:.12em;text-transform:uppercase;color:#a9d6c8;font-weight:800}
      h1{font-size:clamp(1.7rem,7vw,2.6rem);line-height:1.12;margin:.4rem 0 .6rem}h2{font-size:1.25rem;margin:0 0 .6rem}h3{font-size:1.05rem;margin:0 0 .4rem}
      .card{background:var(--card);border:1px solid var(--line);border-radius:14px;padding:16px;margin:12px 0}
      .grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(130px,1fr));gap:8px}
      .stat{background:#fff;border:1px solid var(--line);border-radius:10px;padding:10px;text-align:center}
      .stat .num{font-size:1.4rem;font-weight:800;color:var(--teal)}.stat .lbl{font-size:.78rem;color:var(--muted);text-transform:uppercase}
      .button{display:inline-block;padding:10px 14px;border-radius:10px;background:var(--teal);color:#fff;font-weight:700;text-decoration:none}
      .small{font-size:.88rem;color:var(--muted)}
      </style>
      </head>
      <body><main>
      <header>
        <div class="eyebrow">@just3ws-mike · Google Drive Mobile Cockpit</div>
        <h1>Media Pipeline Live Pulse</h1>
        <p class="small" style="color:#cae1d7">Updated #{CGI.escapeHTML(Time.current.strftime('%Y-%m-%d %H:%M %Z'))} · Quota: <strong>#{CGI.escapeHTML(quota_state)}</strong> (#{quota[:spent_today]}/#{quota[:daily_budget]} units)</p>
      </header>
      <section class="card">
        <h2>Queue Pulse</h2>
        <div class="grid">
          <div class="stat"><div class="num">#{queues[:staged]}</div><div class="lbl">Staged</div></div>
          <div class="stat"><div class="num">#{queues[:hydrating]}</div><div class="lbl">Hydrating</div></div>
          <div class="stat"><div class="num">#{queues[:pending]}</div><div class="lbl">Pending</div></div>
          <div class="stat"><div class="num">#{queues[:enriched]}</div><div class="lbl">Enriched</div></div>
          <div class="stat"><div class="num">#{queues[:blocked]}</div><div class="lbl">Blocked</div></div>
          <div class="stat"><div class="num">#{queues[:failed]}</div><div class="lbl">Failed</div></div>
          <div class="stat"><div class="num">#{queues[:processed]}</div><div class="lbl">Processed</div></div>
        </div>
      </section>
      <section class="card">
        <h2>Needs Review: Blocked Assets (#{blocked_assets.size})</h2>
        <p class="small">Each blocked video now lives physically inside its series <code>blocked/</code> folder with a companion <code>.card.md</code> dossier.</p>
        <ul>#{blocked_rows.presence || '<li>None</li>'}</ul>
      </section>
      <section class="card">
        <h2>Staged Airlock Candidates (#{staged_items.size})</h2>
        <p class="small">Drop mobile videos into <code>just3ws-mike/staged/</code> or any series <code>staged/</code> folder.</p>
        <ul>#{staged_rows.presence || '<li>None</li>'}</ul>
      </section>
      <section>
        <h2>Share Deck: Latest 15 Published Videos</h2>
        #{share_cards}
      </section>
      </main></body></html>
    HTML
  end

  def write_channel_cockpit_guides!
    md_content = build_channel_cockpit_markdown
    html_content = build_channel_cockpit_html

    readme_path = File.join(@base_dir, "README.md")
    html_path = File.join(@base_dir, "index.html")
    write_cloud_file(readme_path, md_content)
    write_cloud_file(html_path, html_content)

    cockpit_dir = File.join(@base_dir, "00-mobile-cockpit")
    FileUtils.mkdir_p(cockpit_dir)
    write_cloud_file(File.join(cockpit_dir, "README.md"), md_content)
    write_cloud_file(File.join(cockpit_dir, "index.html"), html_content)

    { readme: readme_path, html: html_path }
  end

  def write_notebooklm_anthologies!
    corpus_dir = File.join(@base_dir, NOTEBOOKLM_DIR_NAME)
    FileUtils.mkdir_p(corpus_dir)
    written = []

    MediaTarget.find_each do |target|
      assets = MediaAsset.where(media_target: target, status: %w[enriched blocked processed])
                         .where.not(transcript_text: [nil, ""])
                         .order(recorded_at: :desc, created_at: :desc)
      next if assets.empty?

      lines = [
        "# #{target.series_name.presence || target.slug} - Complete Transcript & Context Anthology",
        "",
        "- **Series Slug:** `#{target.slug}`",
        "- **Playlist ID:** `#{target.playlist_id}`",
        "- **Total Transcribed Episodes in Corpus:** #{assets.size}",
        "- **Generated:** #{Time.current.strftime('%Y-%m-%d %H:%M %Z')}",
        "",
        "This document is automatically maintained by `media-pipeline` for Google NotebookLM, Gemini in Google Workspace, and mobile full-text search.",
        ""
      ]

      assets.find_each do |a|
        yt = a.video_id.present? ? "https://youtu.be/#{a.video_id}" : "not_uploaded_yet"
        lines += [
          "---",
          "",
          "## Episode ##{a.id}: #{a.title.presence || a.filename}",
          "",
          "- **Filename:** `#{a.filename}` | **Status:** `#{a.status}` | **Privacy:** `#{a.privacy}`",
          "- **Recorded:** #{a.recorded_at&.strftime('%Y-%m-%d %H:%M') || 'Unknown'} | **Published:** #{a.published_at&.strftime('%Y-%m-%d %H:%M') || 'Pending'}",
          "- **YouTube URL:** #{yt}",
          "- **Affective Tone:** `#{a.emotional_tone}` (Insight: #{a.insight_score}, Frustration: #{a.frustration_score}, Mindfulness Flag: #{a.mindfulness_flag?})"
        ]
        if a.lessons_learned.present?
          lines << "- **Key Takeaways:**\n#{a.lessons_learned.strip}"
        end
        lines += [
          "",
          "### Transcript",
          "",
          a.transcript_text.to_s.strip,
          ""
        ]
      end

      path = File.join(corpus_dir, "#{target.slug}-complete-corpus.md")
      write_cloud_file(path, lines.join("\n") + "\n")
      written << path
    end

    written
  end

  def build_command_sheet_rows
    header = [
      "Asset ID", "Series", "Filename", "Curated Title (Editable)",
      "Privacy (private/unlisted/public)", "Evergreen", "Command (approve_title / approve_editorial / cancel)",
      "Current Status", "Hold / Notice", "YouTube URL"
    ]
    rows = [header]

    assets = MediaAsset.includes(:media_target)
                       .where(status: %w[blocked enriched pending hydrating processing failed])
                       .order(updated_at: :desc)
                       .limit(150)
    assets.each do |a|
      yt = a.video_id.present? ? "https://youtu.be/#{a.video_id}" : ""
      rows << [
        a.id.to_s,
        a.media_target&.slug.to_s,
        a.filename.to_s,
        a.title.to_s,
        a.privacy.presence || a.media_target&.default_privacy || "unlisted",
        (a.evergreen? || a.evergreen_candidate?).to_s,
        "",
        a.status.to_s,
        a.error_message.to_s,
        yt
      ]
    end

    rows
  end

  private

  def series_dirs
    return [] unless File.directory?(@base_dir)

    Dir.glob(File.join(@base_dir, "*")).select do |d|
      File.directory?(d) && !File.basename(d).start_with?("_", ".", "00-") && File.basename(d) != "staged"
    end.sort
  end

  def list_regular_files(dir)
    Dir.glob(File.join(dir, "**", "*")).select do |f|
      File.file?(f) && !File.basename(f).start_with?(".")
    end.sort
  end

  def video_file?(path)
    VIDEO_EXTENSIONS.include?(File.extname(path).downcase)
  end

  def allocated_bytes(path)
    (File.stat(path).blocks * 512)
  rescue StandardError
    0
  end

  def derive_sidecar_stem(filename)
    filename.sub(/\.(?:state\.json|error\.log|blocked\.json|manifest\.json|metadata\.json|card\.md|yml|yaml|json|vtt|txt|prompt|md|jpg|jpeg|png)\z/i, "")
            .sub(/\.(?:mp4|mov|m4v|mkv)\z/i, "")
  end

  def find_matching_asset_for_stem(target, stem)
    return nil unless target && stem.present?

    VIDEO_EXTENSIONS.each do |ext|
      asset = MediaAsset.find_by(media_target: target, filename: "#{stem}#{ext}")
      return asset if asset
    end
    nil
  end

  def discover_stray_root_videos
    my_drive_dir = File.expand_path("~/Library/CloudStorage/GoogleDrive-mike@just3ws.com/My Drive")
    return [] unless File.directory?(my_drive_dir)

    Dir.glob(File.join(my_drive_dir, "*.{mp4,mov,m4v,mkv}")).filter_map do |vpath|
      next unless File.file?(vpath)

      fname = File.basename(vpath)
      asset = MediaAsset.find_by(filename: fname)
      {
        filename: fname,
        path: vpath,
        size_bytes: (File.size(vpath) rescue 0),
        allocated_bytes: allocated_bytes(vpath),
        in_database: !asset.nil?,
        asset_id: asset&.id
      }
    end
  end

  def file_provider_uploaded?(path)
    return false unless File.executable?("/usr/bin/fileproviderctl")

    real_path = File.realpath(path)
    out, _err, status = Open3.capture3("/usr/bin/fileproviderctl", "evaluate", real_path)
    return false unless status.success?

    out.include?("isUploaded = 1;") && out.include?("isUploading = 0;")
  rescue StandardError
    false
  end

  def evict_file_provider_item(path)
    return false unless File.executable?("/usr/bin/swift")

    script = <<~SWIFT
      import Foundation
      let url = URL(fileURLWithPath: CommandLine.arguments[1]).resolvingSymlinksInPath()
      do {
        try FileManager.default.evictUbiquitousItem(at: url)
        exit(0)
      } catch {
        FileHandle.standardError.write(Data("\\(error)\\n".utf8))
        exit(1)
      }
    SWIFT
    _out, _err, status = Open3.capture3("/usr/bin/swift", "-e", script, path)
    return false unless status.success?

    sleep 0.2
    allocated_bytes(path).zero?
  rescue StandardError
    false
  end

  def write_cloud_file(path, content, max_attempts: 3)
    attempts = 0
    begin
      attempts += 1
      # Dataless FileProvider placeholders (0 allocated blocks) can deadlock
      # rb_sysopen(O_TRUNC) with Errno::EDEADLK; unlink before writing fresh bytes.
      File.unlink(path) if File.exist?(path) && allocated_bytes(path).zero?
      File.write(path, content)
    rescue Errno::EDEADLK, Errno::ETIMEDOUT
      raise if attempts >= max_attempts

      OtelMetricsService.record_fileprovider_retry(operation: "write_cloud_file")
      sleep(0.25 * (2**(attempts - 1)))
      retry
    rescue Errno::EPERM => e
      # launchd-spawned ruby may lack macOS TCC access to ~/Library/CloudStorage;
      # record handled error for visibility and let Drive v3 sync proceed.
      Rails.error.report(e, handled: true, severity: :warning, context: { path: path.to_s }) if defined?(Rails)
      Rails.logger.warn("GoogleDriveWorkspaceService: skipping local cloud write (#{e.message})") if defined?(Rails)
      nil
    end
  end
end
