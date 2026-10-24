# frozen_string_literal: true

require "open3"
require "fileutils"
require "yaml"

class ProcessMediaAssetJob < ApplicationJob
  queue_as :default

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

    tracer = OpenTelemetry.tracer_provider.tracer("media-pipeline")
    tracer.in_span("media.process_asset", attributes: {
      "asset.id" => asset.id,
      "asset.filename" => asset.filename,
      "target.slug" => target.slug
    }) do |span|
      asset.update!(status: :processing, error_message: nil, error_context: nil)

      # 1. Inspect companion sidecars
      sidecar_data = load_sidecar(asset.file_path)
      asset.update!(sidecar_data: sidecar_data) if sidecar_data.present?

      # 2. Extract Audio
      wav_path = extract_audio(asset.file_path)

      # 3. Transcribe with ztranscribe on Apple Silicon Metal
      transcript = transcribe_audio(wav_path, target)
      asset.update!(
        transcript_text: transcript[:text],
        transcript_vtt: transcript[:vtt]
      )

      # 4. Resolve Metadata bounds
      metadata = resolve_metadata(asset, target, sidecar_data, transcript)
      asset.update!(
        title: metadata[:title],
        description: metadata[:description],
        tags: metadata[:tags],
        privacy: metadata[:privacy]
      )

      # 5. YouTube API Quota Pre-flight
      if quota_in_cooldown?
        asset.update!(status: :blocked, error_message: "Daily YouTube API quota in cooldown until 2:00 AM CT")
        span.set_attribute("youtube.quota_blocked", true)
        return
      end

      # 6. Upload Video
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

      upload_result = client.upload_video(asset.file_path, payload)
      video_id = upload_result["id"]
      asset.update!(video_id: video_id, status: :uploaded)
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

      # 9. Cloud Archive Mirror & Local NVMe SSD Release
      mirror_and_release(asset, target)

      asset.update!(status: :processed)
    end
  rescue StandardError => e
    asset.update(
      status: :failed,
      error_message: e.message,
      error_context: e.backtrace&.take(15)&.join("\n")
    )
    raise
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
    prompt = "UGtastic, Software Craftsmanship, Chicago Alt.NET, NUnit, NHibernate, StructureMap, Ruby, Rails, RSpec, Obtiva"

    cmd = ["nice", "-n", "15", ztranscribe_bin, wav_path, "--out-dir", out_dir, "--profile", "standard", "--prompt", prompt]
    _out, _err, _status = Open3.capture3(*cmd)

    stem = File.basename(wav_path, ".*")
    txt_file = File.join(out_dir, "#{stem}.txt")
    vtt_file = File.join(out_dir, "#{stem}.vtt")

    text = File.exist?(txt_file) ? File.read(txt_file).strip : ""
    vtt = File.exist?(vtt_file) ? File.read(vtt_file).strip : ""

    { text: text, vtt: vtt }
  end

  def find_ztranscribe_binary
    candidates = [
      File.expand_path("~/.config/zsh/bin/ztranscribe"),
      File.expand_path("~/.config/zsh/recipes/yt-transcribe")
    ]
    candidates.find { |p| File.exist?(p) && File.executable?(p) }
  end

  def resolve_metadata(asset, target, sidecar, transcript)
    # Title resolution: Sidecar > Clean Transcript snippet > Filename fallback
    raw_title = if sidecar[:title].present?
                  sidecar[:title]
                elsif transcript[:text].present?
                  words = transcript[:text].split.take(8).join(" ")
                  "#{target.series_name}: #{words}"
                else
                  File.basename(asset.filename, ".*")
                end

    title = raw_title.to_s.strip.slice(0, 100)

    # Description resolution: Sidecar > Template > Fallback
    raw_desc = if sidecar[:description].present?
                 sidecar[:description]
               elsif target.description_template.present?
                 target.description_template
               else
                 "Recorded with Mike Hall. Series: #{target.series_name}."
               end

    # Strip angle brackets to satisfy YouTube API constraints
    clean_desc = raw_desc.to_s.gsub(/[<>]/, "").strip.slice(0, 5000)

    tags = (Array(sidecar[:tags]) + Array(target.tags)).uniq.map(&:to_s).take(20)
    privacy = sidecar[:privacy] || target.default_privacy || "unlisted"

    { title: title, description: clean_desc, tags: tags, privacy: privacy }
  end

  def quota_in_cooldown?
    cooldown_marker = File.expand_path("~/.local/state/just3ws/youtube_quota_cooldown.json")
    return false unless File.exist?(cooldown_marker)

    data = JSON.parse(File.read(cooldown_marker)) rescue {}
    resets_at = Time.parse(data["resets_at"]) rescue nil
    return false unless resets_at

    Time.now < resets_at
  end

  def mirror_and_release(asset, target)
    cloud_base = "/Users/mike/Library/CloudStorage/GoogleDrive-mike@just3ws.com/My Drive/Media Intake/whoistechcmty"
    return unless Dir.exist?(cloud_base)

    target_archive_dir = File.join(cloud_base, target.slug, "processed", Time.now.strftime("%Y-%m"))
    FileUtils.mkdir_p(target_archive_dir)

    cloud_dest = File.join(target_archive_dir, asset.filename)
    if File.exist?(asset.file_path)
      FileUtils.cp(asset.file_path, cloud_dest)
      if File.exist?(cloud_dest) && File.size(cloud_dest) == File.size(asset.file_path)
        FileUtils.rm_f(asset.file_path)
      end
    end
  end
end
