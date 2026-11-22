# frozen_string_literal: true

require "csv"
require "json"

class PipelineInventoryService
  # Inventory item representing a media file known to the system
  InventoryItem = Struct.new(
    :id,
    :filename,
    :original_filename,
    :status,
    :target_slug,
    :series_name,
    :file_size_bytes,
    :duration_seconds,
    :video_id,
    :youtube_url,
    :title,
    :file_path,
    :error_message,
    :recorded_at,
    :published_at,
    :updated_at,
    :source_type,
    keyword_init: true
  ) do
    def human_size
      return "0 B" unless file_size_bytes.to_i.positive?

      units = %w[B KB MB GB TB]
      exp = (Math.log(file_size_bytes) / Math.log(1024)).to_i
      exp = units.length - 1 if exp > units.length - 1
      format("%.2f %s", file_size_bytes.to_f / (1024**exp), units[exp])
    end

    def human_duration
      return "--:--" unless duration_seconds.to_i.positive?

      mins = duration_seconds.to_i / 60
      secs = duration_seconds.to_i % 60
      format("%02d:%02d", mins, secs)
    end
  end

  # Result of comparing a source video file against the system manifest
  SourceAuditItem = Struct.new(
    :source_path,
    :filename,
    :file_size_bytes,
    :classification,
    :matched_item,
    :details,
    keyword_init: true
  ) do
    def human_size
      return "0 B" unless file_size_bytes.to_i.positive?

      units = %w[B KB MB GB TB]
      exp = (Math.log(file_size_bytes) / Math.log(1024)).to_i
      exp = units.length - 1 if exp > units.length - 1
      format("%.2f %s", file_size_bytes.to_f / (1024**exp), units[exp])
    end
  end

  # Builds complete system manifest across database and filesystem queues
  def self.system_manifest
    items = []
    seen_filenames = {}

    # 1. All database assets
    MediaAsset.includes(:media_target).find_each do |asset|
      yt_url = asset.video_id.present? ? "https://youtu.be/#{asset.video_id}" : nil
      item = InventoryItem.new(
        id: asset.id,
        filename: asset.filename,
        original_filename: asset.original_filename,
        status: asset.status,
        target_slug: asset.media_target&.slug,
        series_name: asset.media_target&.series_name,
        file_size_bytes: asset.file_size_bytes,
        duration_seconds: asset.duration_seconds,
        video_id: asset.video_id,
        youtube_url: yt_url,
        title: asset.title,
        file_path: asset.file_path,
        error_message: asset.error_message,
        recorded_at: asset.recorded_at,
        published_at: asset.published_at,
        updated_at: asset.updated_at,
        source_type: :database
      )
      items << item
      seen_filenames[asset.filename] = item
    end

    # 2. Filesystem staging, hydrating, pending, processing, enriched, blocked, failed, corrupt, and processed archives across local and cloud
    bases = PipelineConfigService.unique_intake_roots
    MediaTarget.find_each do |target|
      bases.each do |base|
        %w[staged hydrating pending processing enriched blocked failed corrupt processed].each do |stage|
          pattern = if stage == "processed"
                      File.join(base, target.slug, "processed", "**", "*.{mp4,mov,m4v,mkv}")
          else
                      File.join(base, target.slug, stage, "*.{mp4,mov,m4v,mkv}")
          end

          Dir.glob(pattern).each do |path|
            fname = File.basename(path)
            next if seen_filenames[fname]

            size = (File.size(path) rescue 0)
            status_label = case stage
            when "staged" then "staged"
            when "hydrating" then "hydrating"
            when "enriched" then "enriched"
            when "blocked" then "blocked"
            when "failed" then "failed"
            when "corrupt" then "corrupt"
            when "processing" then "processing"
            when "processed" then "unregistered_processed"
            else "pending"
            end

            err_msg = case stage
            when "corrupt" then "Intake quarantine / corrupt moov atom"
            when "processed" then "Physical file in processed archive, but missing from database / YouTube record"
            end

            item = InventoryItem.new(
              id: nil,
              filename: fname,
              original_filename: fname,
              status: status_label,
              target_slug: target.slug,
              series_name: target.series_name,
              file_size_bytes: size,
              duration_seconds: nil,
              video_id: nil,
              youtube_url: nil,
              title: nil,
              file_path: path,
              error_message: err_msg,
              recorded_at: nil,
              published_at: nil,
              updated_at: (File.mtime(path) rescue Time.current),
              source_type: :"filesystem_#{stage}"
            )
            items << item
            seen_filenames[fname] = item
          end
        end
      end
    end

    # 3. Parent and unassigned staging roots (e.g. direct phone uploads)
    parent_staging_dirs = bases.map { |b| [File.join(b, "staged"), File.join(File.dirname(b), "staged")] }.flatten.uniq
    parent_staging_dirs.each do |dir|
      next unless Dir.exist?(dir) rescue false

      Dir.glob(File.join(dir, "*.{mp4,mov,m4v,mkv}")).each do |path|
        fname = File.basename(path)
        next if seen_filenames[fname]

        size = (File.size(path) rescue 0)
        item = InventoryItem.new(
          id: nil,
          filename: fname,
          original_filename: fname,
          status: "staged",
          target_slug: "unassigned",
          series_name: "Unassigned Staging",
          file_size_bytes: size,
          duration_seconds: nil,
          video_id: nil,
          youtube_url: nil,
          title: nil,
          file_path: path,
          error_message: nil,
          recorded_at: nil,
          published_at: nil,
          updated_at: (File.mtime(path) rescue Time.current),
          source_type: :filesystem_staged
        )
        items << item
        seen_filenames[fname] = item
      end
    end

    items
  end

  # Compare a directory or array of source video files against the system manifest
  def self.audit_source(source_path_or_files)
    manifest = system_manifest
    by_filename = manifest.group_by(&:filename)
    by_size = manifest.group_by(&:file_size_bytes)

    files = if source_path_or_files.is_a?(Array)
              source_path_or_files
    elsif File.directory?(source_path_or_files)
              Dir.glob(File.join(source_path_or_files, "**", "*.{mp4,mov,m4v,mkv}"))
    elsif File.file?(source_path_or_files)
              [source_path_or_files]
    else
              []
    end

    results = []

    files.sort.each do |fpath|
      fname = File.basename(fpath)
      fsize = (File.size(fpath) rescue 0)
      matches = by_filename[fname] || []

      if matches.empty?
        # Check if matched by exact size under different name
        size_matches = (by_size[fsize] || []).reject { |m| m.file_size_bytes.to_i.zero? }
        if size_matches.any?
          m = size_matches.first
          results << SourceAuditItem.new(
            source_path: fpath,
            filename: fname,
            file_size_bytes: fsize,
            classification: :potential_rename,
            matched_item: m,
            details: "Exact byte size match with #{m.filename} (#{m.status})"
          )
        else
          results << SourceAuditItem.new(
            source_path: fpath,
            filename: fname,
            file_size_bytes: fsize,
            classification: :unseen,
            matched_item: nil,
            details: "Not in system. Needs upload to staged or pending."
          )
        end
      else
        matched = matches.first
        size_diff = (matched.file_size_bytes.to_i - fsize).abs
        if matched.file_size_bytes.to_i.positive? && size_diff > 4096
          results << SourceAuditItem.new(
            source_path: fpath,
            filename: fname,
            file_size_bytes: fsize,
            classification: :collision,
            matched_item: matched,
            details: "Filename collision! System size: #{matched.human_size}, Source size: #{format('%.2f MB', fsize.to_f / 1.megabyte)}. Rename before uploading."
          )
        elsif matched.status == "processed"
          results << SourceAuditItem.new(
            source_path: fpath,
            filename: fname,
            file_size_bytes: fsize,
            classification: :processed,
            matched_item: matched,
            details: "Already processed and live on YouTube (#{matched.youtube_url})"
          )
        elsif %w[failed blocked corrupt].include?(matched.status)
          results << SourceAuditItem.new(
            source_path: fpath,
            filename: fname,
            file_size_bytes: fsize,
            classification: :errored,
            matched_item: matched,
            details: "Seen by system but failed: #{matched.error_message || matched.status}"
          )
        else
          results << SourceAuditItem.new(
            source_path: fpath,
            filename: fname,
            file_size_bytes: fsize,
            classification: :in_pipeline,
            matched_item: matched,
            details: "Already uploaded and queued in #{matched.status} (#{matched.source_type})"
          )
        end
      end
    end

    results
  end

  # Format manifest as TSV string
  def self.manifest_to_tsv(manifest)
    headers = [
      "ID",
      "STATUS",
      "TARGET",
      "FILENAME",
      "SIZE_BYTES",
      "SIZE_HUMAN",
      "DURATION_SEC",
      "DURATION_HUMAN",
      "VIDEO_ID",
      "YOUTUBE_URL",
      "TITLE",
      "ERROR",
      "FILE_PATH",
      "PUBLISHED_AT",
      "SOURCE_TYPE"
    ]

    rows = [headers.join("\t")]
    manifest.each do |item|
      rows << [
        item.id || "-",
        item.status,
        item.target_slug || "-",
        item.filename,
        item.file_size_bytes || 0,
        item.human_size,
        item.duration_seconds || "-",
        item.human_duration,
        item.video_id || "-",
        item.youtube_url || "-",
        (item.title || "-").gsub(/[\t\r\n]/, " "),
        (item.error_message || "-").gsub(/[\t\r\n]/, " "),
        item.file_path || "-",
        item.published_at&.iso8601 || "-",
        item.source_type
      ].join("\t")
    end
    rows.join("\n")
  end

  # Format source audit comparison as TSV string
  def self.audit_to_tsv(audit_results)
    headers = [
      "FILENAME",
      "CLASSIFICATION",
      "SIZE_BYTES",
      "SIZE_HUMAN",
      "MATCHED_STATUS",
      "MATCHED_TARGET",
      "YOUTUBE_URL",
      "DETAILS",
      "SOURCE_PATH"
    ]

    rows = [headers.join("\t")]
    audit_results.each do |res|
      m = res.matched_item
      rows << [
        res.filename,
        res.classification.to_s.upcase,
        res.file_size_bytes,
        res.human_size,
        m&.status || "-",
        m&.target_slug || "-",
        m&.youtube_url || "-",
        res.details.to_s.gsub(/[\t\r\n]/, " "),
        res.source_path
      ].join("\t")
    end
    rows.join("\n")
  end

  # Format manifest as CSV string
  def self.manifest_to_csv(manifest)
    CSV.generate(headers: true) do |csv|
      csv << [
        "ID",
        "Filename",
        "Original Filename",
        "Status",
        "Target Series",
        "File Size Bytes",
        "Human Size",
        "Duration Sec",
        "Duration Human",
        "YouTube Video ID",
        "YouTube URL",
        "Title",
        "File Path",
        "Error Message",
        "Recorded At",
        "Published At",
        "Source Type"
      ]

      manifest.each do |item|
        csv << [
          item.id,
          item.filename,
          item.original_filename,
          item.status,
          item.target_slug,
          item.file_size_bytes,
          item.human_size,
          item.duration_seconds,
          item.human_duration,
          item.video_id,
          item.youtube_url,
          item.title,
          item.file_path,
          item.error_message,
          item.recorded_at&.iso8601,
          item.published_at&.iso8601,
          item.source_type
        ]
      end
    end
  end

  # Format source audit comparison as CSV string
  def self.audit_to_csv(audit_results)
    CSV.generate(headers: true) do |csv|
      csv << [
        "Filename",
        "Classification",
        "File Size Bytes",
        "Human Size",
        "Source Path",
        "Matched Status",
        "Matched Target",
        "YouTube URL",
        "Details"
      ]

      audit_results.each do |res|
        m = res.matched_item
        csv << [
          res.filename,
          res.classification.to_s.upcase,
          res.file_size_bytes,
          res.human_size,
          res.source_path,
          m&.status,
          m&.target_slug,
          m&.youtube_url,
          res.details
        ]
      end
    end
  end
end
