# frozen_string_literal: true

require "open3"
require "fileutils"
require "yaml"

class ProcessMediaAssetJob < ApplicationJob
  queue_as :media_processing

  # Raised for transient staging backpressure that should defer, never fail, an asset.
  class StagingDeferred < StandardError; end
  # ponytail: fixed defer interval inlined: single-operator conveyor with WIP=1;
  # upgrade trigger: multiple concurrent staging slots or tunable backoff needed.
  STAGING_DEFER_WAIT = 2.minutes
  limits_concurrency to: PipelineConfigService.concurrency_limit, key: ->(_asset_id) { PipelineConfigService.concurrency_key }

  retry_on StandardError, wait: :polynomially_longer, attempts: 3 do |job, error|
    asset = MediaAsset.find_by(id: job.arguments.first)
    if asset
      asset.update(
        status: :failed,
        error_message: error.message,
        error_context: error.backtrace&.take(15)&.join("\n")
      )
    end
  end

  def perform(asset_id)
    asset = MediaAsset.find(asset_id)
    target = asset.media_target
    working_file = nil

    # Idempotency Guard: if asset has already uploaded to YouTube, transition to processed
    if asset.video_id.present?
      asset.update!(status: :processed, error_message: nil, error_context: nil)
      asset.record_event!("completed", from_status: asset.status, to_status: "processed", details: { "video_id" => asset.video_id, "idempotent" => true })
      Rails.logger.info("ProcessMediaAssetJob: Asset #{asset.id} (#{asset.filename}) already uploaded (#{asset.video_id}). Marked processed.")
      return
    end

    # Duplicate Record Guard: if another asset record for the same target and file was already processed
    duplicate = MediaAsset.where(media_target_id: asset.media_target_id, filename: asset.filename)
                          .where.not(id: asset.id)
                          .find_by(status: [:processed, :processing])
    if duplicate
      Rails.logger.info("ProcessMediaAssetJob: Asset #{asset.id} is duplicate of #{duplicate.id} (#{asset.filename}). Cancelling.")
      asset.destroy
      return
    end

    tracer = OpenTelemetry.tracer_provider.tracer("media-pipeline")
    tracer.in_span("media.process_asset", attributes: {
      "asset.id" => asset.id,
      "asset.filename" => asset.filename,
      "target.slug" => target.slug
    }) do |span|
      asset.update!(status: :processing, error_message: nil, error_context: nil)
      asset.transition_queue_dir!("processing")
      asset.record_event!("processing_started", from_status: "pending", to_status: "processing")

      # Stage cloud storage files locally to avoid macOS FileProvider deadlock
      working_file = stage_working_file(asset.file_path)

      # 1. Inspect companion sidecars
      sidecar_data = load_sidecar(working_file)
      sidecar_data = load_sidecar(asset.file_path) if sidecar_data.blank?
      asset.update!(sidecar_data: sidecar_data) if sidecar_data.present?

      # 2. Extract EXIF, Geolocation, and duration
      exif = VideoMetadataExtractor.extract(working_file)
      lat = exif[:latitude].presence || sidecar_data&.dig("latitude")
      lng = exif[:longitude].presence || sidecar_data&.dig("longitude")
      alt = exif[:altitude].presence || sidecar_data&.dig("altitude")
      rec = exif[:recorded_at].presence || sidecar_data&.dig("recorded_at") || asset.created_at

      asset.update!(
        latitude: lat,
        longitude: lng,
        altitude: alt,
        recorded_at: rec,
        duration_seconds: exif[:duration_seconds],
        exif_metadata: exif[:exif_metadata]
      )
      if lat.present?
        asset.record_event!("geolocation_extracted", details: {
          "latitude" => lat,
          "longitude" => lng,
          "recorded_at" => rec
        })
      end

      # 3. Audio Extraction & 4. Transcription Resumption Guard
      transcript =
        if asset.transcript_text.present? && asset.transcript_vtt.present?
          Rails.logger.info("ProcessMediaAssetJob: Asset #{asset.id} already has completed transcription. Skipping audio DSP and Whisper STT.")
          asset.record_event!("transcription_reused", details: { "chars" => asset.transcript_text.length })
          { text: asset.transcript_text, vtt: asset.transcript_vtt }
        else
          # 3. Extract Audio
          wav_path = extract_audio(working_file)
          asset.record_event!("audio_extracted", details: { "wav_path" => wav_path })

          # 4. Transcribe with ztranscribe on Apple Silicon Metal
          t_data = transcribe_audio(wav_path, target)
          asset.update!(
            transcript_text: t_data[:text],
            transcript_vtt: t_data[:vtt]
          )
          asset.record_event!("transcription_completed", details: { "chars" => t_data[:text]&.length })
          t_data
        end

      # 4. Resolve Metadata bounds
      metadata = resolve_metadata(asset, target, sidecar_data, transcript)
      archetype_classification = PipelineClassifierService.classify_archetype(transcript[:text], filename: asset.filename)
      asset.update!(
        title: metadata[:title],
        description: metadata[:description],
        tags: metadata[:tags],
        privacy: metadata[:privacy],
        evergreen: metadata[:evergreen]
      )
      asset.record_event!("metadata_resolved", details: {
        "archetype_decision" => archetype_classification[:decision],
        "archetype_confidence" => archetype_classification[:confidence],
        "evergreen" => metadata[:evergreen]
      })
      asset.record_version_snapshot(source: "stt_initial")
      asset.export_sidecar_yaml!

      # 5. YouTube API Quota Pre-flight
      if YoutubeQuotaService.in_cooldown?
        asset.update!(status: :blocked, error_message: "Daily YouTube API quota in cooldown until 2:00 AM CT")
        asset.record_event!("quota_blocked", from_status: "processing", to_status: "blocked", details: { "resets_at" => YoutubeQuotaService.next_reset_time.iso8601 })
        span.set_attribute("youtube.quota_blocked", true)
        return
      end

      # 6. Upload Video (or simulated upload if in dry run mode)
      is_dry_run = ENV["PIPELINE_DRY_RUN"] == "true" || sidecar_data&.dig("dry_run") == true

      if is_dry_run
        video_id = "sim_#{SecureRandom.hex(6)}"
        Rails.logger.info("ProcessMediaAssetJob: Dry run active. Simulated upload with video_id=#{video_id}")
        asset.update!(video_id: video_id, status: :uploaded)
        asset.record_event!("uploaded_to_youtube", details: { "video_id" => video_id, "dry_run" => true })
        span.set_attribute("youtube.video_id", video_id)
        span.set_attribute("youtube.dry_run", true)
      else
        client = YoutubeClient.new
        payload = {
          snippet: {
            title: metadata[:title],
            description: metadata[:description],
            tags: metadata[:tags],
            categoryId: target.category_id || "28"
          },
          status: {
            privacyStatus: metadata[:privacy],
            selfDeclaredMadeForKids: false
          }
        }

        upload_result = client.upload_video(working_file, payload)
        video_id = upload_result["id"]
        asset.update!(video_id: video_id, status: :uploaded)
        asset.record_event!("uploaded_to_youtube", details: { "video_id" => video_id })
        span.set_attribute("youtube.video_id", video_id)

        # 7. Upload captions if available
        if transcript[:vtt].present?
          begin
            client.upload_caption(video_id, transcript[:vtt])
          rescue StandardError => e
            Rails.logger.warn("Caption upload skipped: #{e.message}")
          end
        end

        # 8. Add to Series Playlist
        if target.playlist_id.present?
          client.add_playlist_item(target.playlist_id, video_id)
          asset.update!(youtube_playlist_id: target.playlist_id)
        end

        # 8b. Digital Ephemerality Horizon Sweep (public active window + vault retirement)
        if target.ephemerality_enabled?
          begin
            EphemeralityService.reconcile!(target, client: client)
          rescue StandardError => e
            Rails.logger.warn("Ephemerality reconciliation error: #{e.message}")
          end
        end
      end

      # 9. Cloud Archive Mirror & Local NVMe SSD Release
      mirror_and_release(asset, target, working_file)
      asset.record_event!("cloud_mirrored_and_released")

      # 10. Canonical Site Knowledge System Sync (_data/transcripts & _data/video_assets.yml)
      begin
        SiteSyncService.sync_asset!(asset)
      rescue StandardError => e
        Rails.logger.warn("SiteSyncService error: #{e.message}")
      end

      # 11. Vector and Chunk Semantic Indexing (pgvector + nomic-embed)
      begin
        AssetVectorIndexService.index_asset!(asset)
      rescue StandardError => e
        Rails.logger.warn("AssetVectorIndexService error: #{e.message}")
      end

      asset.update!(status: :processed)
      asset.export_sidecar_yaml!
      asset.record_event!("completed", from_status: "processing", to_status: "processed")

      # Trigger next queue scan asynchronously after brief delay to release concurrency lock
      ScanIntakeQueuesJob.set(wait: 2.seconds).perform_later
    end
  rescue YoutubeClient::QuotaExceededError => e
    YoutubeQuotaService.record_cooldown!("upstream_quota_blocked", e.message)
    asset.update(
      status: :blocked,
      error_message: "YouTube Data API quota exceeded. Paused in blocked state until 2:00 AM CT.",
      error_context: e.backtrace&.take(10)&.join("\n")
    )
    blocked_path = asset.transition_queue_dir!("blocked")
    if blocked_path.present? && File.exist?(blocked_path)
      blocked_json = File.join(File.dirname(blocked_path), "#{asset.filename}.blocked.json")
      File.write(blocked_json, JSON.pretty_generate({
        "blocked_at" => Time.current.iso8601,
        "reason" => "upstream_quota_blocked",
        "resets_at" => "2:00 AM CT (00:00 PT)",
        "error" => e.message
      }))
    end
    asset.record_event!("quota_blocked", from_status: "processing", to_status: "blocked", details: { "error" => e.message, "resets_at" => YoutubeQuotaService.next_reset_time.iso8601 })
    Rails.logger.warn("ProcessMediaAssetJob: Asset #{asset.id} entered quota cooldown until 2:00 AM CT.")
  rescue StagingDeferred => e
    # Transient backpressure (WIP slot busy, CloudStorage dataless pause): not a failure.
    # Return the asset to pending and reschedule instead of consuming retries.
    asset.update(status: :pending, error_message: nil, error_context: nil)
    asset.restore_to_pending!
    asset.record_event!("staging_deferred", from_status: "processing", to_status: "pending", details: { "reason" => e.message })
    Rails.logger.info("ProcessMediaAssetJob: Asset #{asset.id} deferred (#{e.message}). Rescheduling.")
    self.class.set(wait: STAGING_DEFER_WAIT).perform_later(asset.id)
  rescue StandardError => e
    triage = PipelineClassifierService.classify_error_triage(e.message, backtrace: e.backtrace)
    if triage[:decision] == "upstream_quota_blocked" || e.message.include?("quotaExceeded") || e.message.include?("exceeded your")
      YoutubeQuotaService.record_cooldown!("upstream_quota_blocked", e.message)
      asset.update(
        status: :blocked,
        error_message: "YouTube Data API quota exceeded. Paused in blocked state until 2:00 AM CT.",
        error_context: e.backtrace&.take(10)&.join("\n")
      )
      blocked_path = asset.transition_queue_dir!("blocked")
      if blocked_path.present? && File.exist?(blocked_path)
        blocked_json = File.join(File.dirname(blocked_path), "#{asset.filename}.blocked.json")
        File.write(blocked_json, JSON.pretty_generate({
          "blocked_at" => Time.current.iso8601,
          "reason" => "upstream_quota_blocked",
          "resets_at" => "2:00 AM CT (00:00 PT)",
          "error" => e.message
        }))
      end
      asset.record_event!("quota_blocked", from_status: "processing", to_status: "blocked", details: { "error" => e.message, "triage" => triage[:decision], "resets_at" => YoutubeQuotaService.next_reset_time.iso8601 })
      Rails.logger.warn("ProcessMediaAssetJob: Asset #{asset.id} entered quota cooldown until 2:00 AM CT.")
      return
    end

    asset.update(
      status: :failed,
      error_message: e.message,
      error_context: e.backtrace&.take(15)&.join("\n")
    )
    failed_path = asset.transition_queue_dir!("failed")
    if failed_path.present? && File.exist?(failed_path)
      err_log = File.join(File.dirname(failed_path), "#{asset.filename}.error.log")
      File.write(err_log, "Failed at: #{Time.current.iso8601}\nTriage: #{triage[:decision]} (#{(triage[:confidence] * 100).round(1)}%)\nRemediation: #{triage[:remediation]}\nError: #{e.message}\n\nBacktrace:\n#{e.backtrace&.take(20)&.join("\n")}\n")
    end
    asset.record_event!("failed", from_status: "processing", to_status: "failed", details: {
      "error" => e.message,
      "triage" => triage[:decision],
      "confidence" => triage[:confidence],
      "remediation" => triage[:remediation]
    })
    raise
  ensure
    # Cleanup temporary staging copy if it was created
    if working_file.present? && working_file != asset.file_path && File.exist?(working_file)
      FileUtils.rm_f(working_file)
    end
    # Cleanup scratch audio files to conserve disk
    scratch_dir = Rails.root.join("tmp/scratch/#{File.basename(asset.filename, '.*')}")
    FileUtils.rm_rf(scratch_dir) if Dir.exist?(scratch_dir)
  end

  private

  def load_sidecar(video_path)
    stem = video_path.sub(/\.[^.]+\z/, "")
    yaml_candidates = ["#{stem}.yml", "#{stem}.yaml"]
    sidecar_path = yaml_candidates.find { |p| File.exist?(p) }

    return {} unless sidecar_path

    YAML.safe_load(File.read(sidecar_path), permitted_classes: [Symbol], symbolize_names: true) rescue {}
  end

  def extract_audio(video_path)
    scratch_dir = Rails.root.join("tmp/scratch/#{File.basename(video_path, '.*')}")
    FileUtils.mkdir_p(scratch_dir)
    wav_path = File.join(scratch_dir, "audio_16k.wav")

    return wav_path if File.exist?(wav_path) && File.size(wav_path).positive?

    cmd = ["nice", "-n", "15", "ffmpeg", "-i", video_path, "-vn", "-ar", "16000", "-ac", "1", "-c:a", "pcm_s16le", wav_path, "-y", "-loglevel", "error"]
    _out, err, status = Open3.capture3(*cmd)
    raise "ffmpeg audio extraction failed: #{err}" unless status.success? && File.exist?(wav_path)

    wav_path
  end

  def transcribe_audio(wav_path, target)
    ztranscribe_bin = find_ztranscribe_binary
    return { text: "", vtt: "" } unless ztranscribe_bin && File.exist?(ztranscribe_bin)

    out_dir = File.dirname(wav_path)
    stem = File.basename(wav_path, ".*")
    prompt = "UGtastic, Software Craftsmanship, Chicago Alt.NET, NUnit, NHibernate, StructureMap, Ruby, Rails, RSpec, Obtiva"

    cmd = ["nice", "-n", "15", ztranscribe_bin, wav_path, "--out-dir", out_dir, "--profile", "standard", "--prompt", prompt]
    _out, _err, _status = Open3.capture3(*cmd)

    # ztranscribe outputs to out_dir/stem/stem.txt or out_dir/stem.txt
    expected_dir = File.join(out_dir, stem)
    txt_file = File.join(expected_dir, "#{stem}.txt")
    vtt_file = File.join(expected_dir, "#{stem}.vtt")

    # Fallback to direct out_dir if ztranscribe puts output directly in out_dir
    txt_file = File.join(out_dir, "#{stem}.txt") unless File.exist?(txt_file)
    vtt_file = File.join(out_dir, "#{stem}.vtt") unless File.exist?(vtt_file)

    text = File.exist?(txt_file) ? File.read(txt_file).strip : ""
    vtt = File.exist?(vtt_file) ? File.read(vtt_file).strip : ""

    # Cleanup nested dir
    FileUtils.rm_rf(expected_dir) if Dir.exist?(expected_dir) && expected_dir != out_dir

    { text: clean_transcript_text(text), vtt: clean_transcript_text(vtt) }
  end

  def clean_transcript_text(str)
    return "" if str.blank?

    cleaned = str.encode("UTF-8", invalid: :replace, undef: :replace, replace: "")
    cleaned = cleaned.gsub(/(\b[A-Za-z\s]{5,30}\b)(?:\s+\1){3,}/i, '\1')
    cleaned.strip
  end

  def find_ztranscribe_binary
    PipelineConfigService.transcription_binaries.find { |p| File.exist?(p) && File.executable?(p) }
  end

  def resolve_metadata(asset, target, sidecar, transcript)
    sidecar = sidecar.with_indifferent_access rescue (sidecar || {})
    transcript ||= {}
    recorded_at = asset.recorded_at || VideoMetadataExtractor.new(asset.file_path).send(:parse_time, nil) || Time.now
    date_str = recorded_at.strftime("%Y-%m-%d")
    date_human = recorded_at.strftime("%B %-d, %Y")

    # 1. Title Resolution
    # DB pre-flight override > Sidecar override > Speech hook > Date fallback. Never raw VID_...
    raw_title = if asset.title.present? && !asset.title.start_with?("VID_")
                  asset.title
    elsif sidecar[:title].present?
                  sidecar[:title]
    elsif transcript[:text].present?
                  hook = VideoMetadataExtractor.extract_hook_from_text(transcript[:text])
                  hook.present? ? "#{target.series_name} (#{date_str}): #{hook}" : "#{target.series_name} (#{date_str})"
    else
                  "#{target.series_name} (#{date_str})"
    end

    title = raw_title.to_s.strip.slice(0, 100)

    # 2. Description Resolution
    # DB pre-flight override > Sidecar override > Template + Spoken Overview
    desc_parts = []
    if asset.description.present? && !asset.description.start_with?("Staged for intake")
      desc_parts << asset.description
    elsif sidecar[:description].present?
      desc_parts << sidecar[:description]
    else
      desc_parts << target.description_template.strip if target.description_template.present?
      notes = sidecar[:notes] || sidecar[:prompt]
      desc_parts << "\nField Notes & Origin Context:\n#{notes.strip}" if notes.present?

      snippet = transcript[:text].to_s.strip.split("\n").first(4).join(" ")
      desc_parts << "\nSpoken Overview:\n\"#{snippet[0..300]}...\"" if snippet.present?
      desc_parts << "\nRecorded: #{date_human}"
    end

    clean_desc = desc_parts.join("\n\n").gsub(/[<>]/, "").strip.slice(0, 5000)
    tags = if asset.tags.present? && Array(asset.tags).any?
             Array(asset.tags).map(&:to_s).take(20)
    else
             (Array(sidecar[:tags]) + Array(target.tags)).uniq.map(&:to_s).take(20)
    end

    # 3. Evergreen & Privacy Resolution
    # DB pre-flight override > Sidecar override > Ephemerality > Target default
    is_evergreen = asset.evergreen? || sidecar[:evergreen] == true || sidecar[:pinned] == true

    privacy = if asset.privacy.present?
                asset.privacy
    elsif sidecar[:privacy].present?
                sidecar[:privacy]
    elsif is_evergreen || target.ephemerality_enabled?
                "public"
    else
                target.default_privacy || "unlisted"
    end

    { title: title, description: clean_desc, tags: tags, privacy: privacy, evergreen: is_evergreen }
  end

  def quota_in_cooldown?
    YoutubeQuotaService.in_cooldown?
  end

  def stage_working_file(source_path)
    return source_path if source_path.blank? || !File.exist?(source_path)
    return source_path unless source_path.to_s.include?("CloudStorage")

    # Guard: Ensure minimum free disk headroom before downloading cloud files
    if available_disk_space_bytes < PipelineConfigService.safety_floor_bytes
      raise "Local NVMe storage degraded (< #{PipelineConfigService.safety_floor_gb} GB available). Halting cloud file download."
    end

    staging_dir = PipelineConfigService.staging_dir
    FileUtils.mkdir_p(staging_dir)
    dest_path = File.join(staging_dir, File.basename(source_path))

    # WIP limit: strictly guarantee at most one active staged file
    existing = Dir.glob(File.join(staging_dir, "*.{mp4,mov,m4v,mkv}"))
    existing_other = existing.reject { |p| p == dest_path }
    if existing_other.any?
      raise StagingDeferred, "WIP limit exceeded: #{existing_other.size} active download already in staging."
    end

    target_size = File.size(source_path)
    return dest_path if File.exist?(dest_path) && File.size(dest_path) == target_size

    # Check if a copy already exists in canonical local NVMe ingress
    local_base = PipelineConfigService.local_base
    local_candidate = Dir.glob(File.join(local_base, "*", "pending", File.basename(source_path))).first
    return local_candidate if local_candidate.present? && File.exist?(local_candidate) && File.size(local_candidate) == target_size

    retries = 0
    max_retries = 120
    last_size = File.exist?(dest_path) ? File.size(dest_path) : 0

    # Stream virtual file in 1 MB chunks with seek resumption to handle APFS FileProvider faults
    while (current_size = File.exist?(dest_path) ? File.size(dest_path) : 0) < target_size
      if current_size > last_size
        retries = 0
        last_size = current_size
      end

      begin
        File.open(source_path, "rb") do |src|
          src.seek(current_size)
          File.open(dest_path, "ab") do |dst|
            while (chunk = src.read(1024 * 1024))
              dst.write(chunk)
            end
          end
        end
      rescue Errno::EPERM => e
        Rails.logger.warn("stage_working_file: Fallback copy via system cp on #{File.basename(source_path)} (#{e.class}: #{e.message})")
        if system("/bin/cp", source_path, dest_path) && File.exist?(dest_path) && File.size(dest_path) == target_size
          break
        end

        raise "Cloud storage file access denied by OS permissions (#{e.message}). Ensure Full Disk Access is active or stage file to #{PipelineConfigService.local_root}."
      rescue Errno::EDEADLK, Errno::ETIMEDOUT => e
        retries += 1
        if retries <= max_retries
          Rails.logger.warn("stage_working_file: APFS dataless pause on #{File.basename(source_path)} at #{File.exist?(dest_path) ? File.size(dest_path) : 0}/#{target_size} bytes. Pausing 3s for CloudStorage download (#{retries}/#{max_retries}).")
          sleep 3
          next
        else
          raise StagingDeferred, "Cloud storage file streaming error after #{max_retries} attempts: #{e.message}. Deferring."
        end
      end
    end

    dest_path
  end

  def available_disk_space_bytes
    output = `df -k / | tail -1`.strip.split(/\s+/)
    output[3].to_i * 1024
  rescue StandardError
    10.gigabytes
  end

  def mirror_and_release(asset, target, working_file = nil)
    archive_base = PipelineConfigService.archive_base
    return unless Dir.exist?(archive_base)

    target_archive_dir = File.join(archive_base, target.slug, "processed", Time.now.strftime("%Y-%m"))
    FileUtils.mkdir_p(target_archive_dir)

    source_for_mirror = (working_file.present? && File.exist?(working_file)) ? working_file : asset.file_path
    archive_dest = File.join(target_archive_dir, asset.filename)

    if source_for_mirror.present? && File.exist?(source_for_mirror)
      FileUtils.cp(source_for_mirror, archive_dest) unless source_for_mirror == archive_dest
      if File.exist?(archive_dest) && File.size(archive_dest) == File.size(source_for_mirror)
        archive_sidecar = File.join(target_archive_dir, "#{File.basename(asset.filename, '.*')}.yml")
        asset.export_sidecar_yaml!(archive_sidecar)

        if File.exist?(asset.file_path) && asset.file_path != archive_dest && !asset.file_path.include?("CloudStorage")
          FileUtils.rm_f(asset.file_path)
          FileUtils.rm_f("#{asset.file_path}.state.json")
        end

        if (cloud_base = PipelineConfigService.cloud_base)
          cloud_pending_file = File.join(cloud_base, target.slug, "pending", asset.filename)
          FileUtils.rm_f(cloud_pending_file) rescue nil
        end
      end
    end
  end
end
