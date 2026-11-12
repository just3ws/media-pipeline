# frozen_string_literal: true

require "fileutils"

# StagingPromotionService manages promotion of video recordings from staged airlock directories
# into pending queues for intake, extracting recording dates, EXIF metadata, and companion context.
#
# Follows the Ponytail Principle: fast, local filesystem transitions with atomic moves
# and zero external cloud egress.
class StagingPromotionService
  CAMERA_TIMESTAMP_REGEX = /(?:VID_)?(\d{4})(\d{2})(\d{2})_(\d{2})(\d{2})(\d{2})/
  COMPANION_EXTENSIONS = %w[.yml .yaml .state.json .json .txt .prompt .jpg .jpeg .png].freeze

  class << self
    def promote(filename: nil, file_path: nil, target_slug: nil)
      new(filename: filename, file_path: file_path, target_slug: target_slug).promote
    end

    def promote_all(target_slug: nil)
      new(target_slug: target_slug).promote_all
    end

    def inspect_file(filename: nil, file_path: nil, target_slug: nil)
      new(filename: filename, file_path: file_path, target_slug: target_slug).inspect_file
    end

    def parse_recording_date(filename, path = nil)
      fname = File.basename(filename.to_s)

      # 1. Parse camera timestamp directly from VID_YYYYMMDD_HHMMSS or YYYYMMDD_HHMMSS
      if fname =~ CAMERA_TIMESTAMP_REGEX
        begin
          return Time.zone.local(
            Regexp.last_match(1).to_i,
            Regexp.last_match(2).to_i,
            Regexp.last_match(3).to_i,
            Regexp.last_match(4).to_i,
            Regexp.last_match(5).to_i,
            Regexp.last_match(6).to_i
          )
        rescue ArgumentError
          # Fallback if invalid date components
        end
      end

      # 2. Check companion sidecar YAML if path provided
      if path.present? && File.exist?(path)
        stem = File.basename(path, ".*")
        sidecar_path = File.join(File.dirname(path), "#{stem}.yml")
        if File.exist?(sidecar_path)
          begin
            yaml = YAML.safe_load(File.read(sidecar_path))
            if yaml.is_a?(Hash) && yaml["recorded_at"].present?
              parsed = Time.zone.parse(yaml["recorded_at"].to_s)
              return parsed if parsed
            end
          rescue StandardError
            # Ignore corrupt sidecar parse
          end
        end

        # 3. APFS creation time / birthtime if supported
        begin
          return File.birthtime(path)
        rescue NotImplementedError, Errno::ENOSYS, StandardError
          # Fallback
        end

        # 4. Modification time fallback
        return File.mtime(path) rescue Time.current
      end

      Time.current
    end

    def format_size(bytes)
      b = bytes.to_f
      if b >= 1.gigabyte
        format("%.2f GB", b / 1.gigabyte)
      elsif b >= 1.megabyte
        format("%.1f MB", b / 1.megabyte)
      elsif b >= 1.kilobyte
        format("%.1f KB", b / 1.kilobyte)
      else
        "#{bytes.to_i} B"
      end
    end

    def load_companion_context(file_path)
      return {} if file_path.blank? || !File.exist?(file_path)

      stem = File.basename(file_path, ".*")
      dir = File.dirname(file_path)

      # Check YAML sidecar
      yml_path = File.join(dir, "#{stem}.yml")
      if File.exist?(yml_path)
        begin
          data = YAML.safe_load(File.read(yml_path))
          return data if data.is_a?(Hash)
        rescue StandardError
          # Fall through
        end
      end

      # Check text notes or prompt
      txt_path = File.join(dir, "#{stem}.txt")
      prompt_path = File.join(dir, "#{stem}.prompt")
      note_file = [txt_path, prompt_path].find { |f| File.exist?(f) }

      if note_file
        content = File.read(note_file).strip rescue ""
        return { "notes" => content } if content.present?
      end

      {}
    end
  end

  def initialize(filename: nil, file_path: nil, target_slug: nil)
    @filename = filename
    @file_path = file_path
    @target_slug = target_slug
  end

  def promote
    resolved_path = resolve_staged_path
    raise StandardError, "Staged file not found for '#{@filename || @file_path}'" unless resolved_path && File.exist?(resolved_path)

    target = resolve_media_target(resolved_path)
    raise StandardError, "No valid MediaTarget found for slug '#{@target_slug}'" unless target

    staged_dir = File.dirname(resolved_path)
    channel_dir = File.dirname(staged_dir) # target dir or channel base dir

    hydrating_dir = if File.basename(channel_dir) == target.slug
                      File.join(channel_dir, "hydrating")
    else
                    File.join(File.dirname(channel_dir), target.slug, "hydrating")
    end

    fname = File.basename(resolved_path)
    dest_path = File.join(hydrating_dir, fname)
    asset = MediaAsset.find_by(media_target: target, filename: fname)

    if asset&.hydrating? && File.exist?(asset.file_path)
      return promotion_result(asset, dest_path: asset.file_path, already_promoted: true)
    end

    if asset && !asset.staged? && !asset.hydrating?
      if asset.processed? && resolved_path && File.exist?(resolved_path) && resolved_path != asset.file_path && File.exist?(asset.file_path)
        FileUtils.rm_f(resolved_path)
        stem = File.basename(fname, ".*")
        COMPANION_EXTENSIONS.each do |ext|
          sidecar = File.join(staged_dir, "#{stem}#{ext}")
          FileUtils.rm_f(sidecar) if File.exist?(sidecar)
        end
        Rails.logger.info("[StagingPromotionService] Cleaned up redundant staged copy of already-processed asset ##{asset.id} (#{fname})") if defined?(Rails)
      end
      return promotion_result(asset, dest_path: asset.file_path, already_promoted: true)
    end

    FileUtils.mkdir_p(hydrating_dir)
    if resolved_path != dest_path
      if File.exist?(dest_path)
        raise StandardError, "Hydration destination already exists for '#{fname}'. Inspect both files before retrying."
      end

      FileUtils.mv(resolved_path, dest_path)

      # Move companion sidecars and screenshots
      stem = File.basename(fname, ".*")
      COMPANION_EXTENSIONS.each do |ext|
        sidecar = File.join(staged_dir, "#{stem}#{ext}")
        FileUtils.mv(sidecar, File.join(hydrating_dir, "#{stem}#{ext}")) if File.exist?(sidecar)
      end
    end

    recorded_time = self.class.parse_recording_date(fname, dest_path)
    sz = (File.size(dest_path) rescue asset&.file_size_bytes.to_i)

    # Initialize or update MediaAsset
    asset ||= MediaAsset.find_or_initialize_by(media_target: target, filename: fname)
    from_status = asset.persisted? ? asset.status : "staged"

    asset.assign_attributes(
      original_filename: asset.original_filename.presence || fname,
      file_path: dest_path,
      file_size_bytes: (sz.positive? ? sz : asset.file_size_bytes),
      status: (asset.new_record? ? :staged : asset.status),
      recorded_at: asset.recorded_at.presence || recorded_time,
      error_message: nil,
      error_context: nil
    )
    asset.save!
    asset.begin_hydration! if asset.may_begin_hydration?

    asset.record_event!("enqueued_from_staged", from_status: from_status.presence || "staged", to_status: "hydrating", details: {
      "filename" => fname,
      "target_slug" => target.slug,
      "dest_path" => dest_path,
      "recorded_at" => asset.recorded_at&.iso8601
    })

    HydrateMediaAssetJob.perform_later(asset.id)

    promotion_result(asset, dest_path: dest_path)
  end

  def promote_all
    staged_items = PipelineStatusService.staged_card_payloads
    staged_items = staged_items.select { |i| i[:target_slug] == @target_slug } if @target_slug.present?

    promoted = []
    errors = []

    staged_items.each do |item|
      res = self.class.promote(
        filename: item[:filename],
        file_path: item[:file_path],
        target_slug: item[:target_slug] == "unassigned" ? (@target_slug || MediaTarget.first&.slug) : item[:target_slug]
      )
      promoted << res
    rescue StandardError => e
      errors << { filename: item[:filename], error: e.message }
    end

    {
      total: staged_items.size,
      promoted_count: promoted.size,
      promoted: promoted,
      errors: errors
    }
  end

  def inspect_file
    resolved_path = resolve_staged_path
    return nil unless resolved_path && File.exist?(resolved_path)

    target = resolve_media_target(resolved_path)
    fname = File.basename(resolved_path)
    sz = (File.size(resolved_path) rescue 0)
    rec_time = self.class.parse_recording_date(fname, resolved_path)
    companion = self.class.load_companion_context(resolved_path)

    # Safe EXIF metadata extraction
    exif = VideoMetadataExtractor.extract(resolved_path) rescue {}

    duration = exif[:duration_seconds]
    dur_formatted = if duration.to_f.positive?
                      mins = (duration / 60).to_i
                      secs = (duration % 60).to_i
                      format("%d:%02d", mins, secs)
    end

    {
      filename: fname,
      file_path: resolved_path,
      target_slug: target&.slug || "unassigned",
      target_series_name: target&.series_name || "Unassigned Staging",
      file_size_bytes: sz,
      file_size_formatted: self.class.format_size(sz),
      recorded_at: rec_time&.iso8601,
      recorded_date_formatted: rec_time&.strftime("%B %-d, %Y"),
      recorded_time_formatted: rec_time&.strftime("%-I:%M %p"),
      relative_age: rec_time ? "#{ActionController::Base.helpers.time_ago_in_words(rec_time)} ago" : nil,
      duration_seconds: duration,
      duration_formatted: dur_formatted,
      latitude: exif[:latitude],
      longitude: exif[:longitude],
      altitude: exif[:altitude],
      companion_sidecar: companion,
      available_targets: MediaTarget.order(:series_name).map { |t| { slug: t.slug, name: t.series_name } }
    }
  end

  private

  def promotion_result(asset, dest_path:, already_promoted: false)
    {
      status: asset.status,
      already_promoted: already_promoted,
      asset_id: asset.id,
      filename: asset.filename,
      target_slug: asset.media_target&.slug,
      target_series_name: asset.media_target&.series_name,
      dest_path: dest_path,
      recorded_at: asset.recorded_at&.iso8601,
      recorded_date_formatted: asset.recorded_at&.strftime("%B %-d, %Y"),
      file_size_formatted: self.class.format_size(asset.file_size_bytes.to_i)
    }
  end

  def resolve_staged_path
    return @file_path if @file_path.present? && File.exist?(@file_path)

    bases = [PipelineConfigService.local_base, PipelineConfigService.cloud_base].compact.uniq
    candidate_filename = @filename || File.basename(@file_path.to_s)
    return nil if candidate_filename.blank?

    # Search in targets
    MediaTarget.find_each do |target|
      bases.each do |base|
        %w[staged hydrating].each do |queue|
          p = File.join(base, target.slug, queue, candidate_filename)
          return p if File.exist?(p)
        end
      end
    end

    # Search in unassigned bases
    bases.each do |base|
      %w[staged hydrating].each do |queue|
        p = File.join(base, queue, candidate_filename)
        return p if File.exist?(p)
      end
    end

    nil
  end

  def resolve_media_target(path)
    return MediaTarget.find_by(slug: @target_slug) if @target_slug.present? && @target_slug != "unassigned"

    dir_slug = File.basename(File.dirname(File.dirname(path)))
    MediaTarget.find_by(slug: dir_slug) || MediaTarget.first
  end
end
