# frozen_string_literal: true

require "open3"

# Archives transcribed audio (.m4a for offline listening) and/or video (.mp4 for
# offline study/screenshots) to Google Drive under
# just3ws-mike/transcriptions-archive/{audio,video}/ via GoogleDriveClient.
class GoogleDriveArchiveService
  ROOT_FOLDER_NAME = "transcriptions-archive"

  def self.archive!(local_media_path:, title:, mode:, client: GoogleDriveClient.new)
    new(client: client).archive!(local_media_path: local_media_path, title: title, mode: mode)
  end

  def initialize(client: GoogleDriveClient.new)
    @client = client
  end

  def archive!(local_media_path:, title:, mode:)
    return {} if mode.to_s == "none"
    raise ArgumentError, "Source media missing: #{local_media_path}" unless File.file?(local_media_path)

    slug = title.to_s.parameterize[0, 70].presence || File.basename(local_media_path, ".*").parameterize
    result = {}

    if %w[audio_only video_and_audio].include?(mode.to_s)
      audio_folder = ensure_archive_subfolder("audio")
      m4a_path = "#{local_media_path}.archive.m4a"
      extract_m4a!(local_media_path, m4a_path)
      uploaded_audio = @client.upload_media_file(
        local_path: m4a_path,
        name: "#{slug}.m4a",
        parent_id: audio_folder,
        mime_type: "audio/mp4"
      )
      FileUtils.rm_f(m4a_path)
      result[:drive_audio_file_id] = uploaded_audio["id"]
      result[:drive_audio_url] = uploaded_audio["webViewLink"]
    end

    if mode.to_s == "video_and_audio"
      video_folder = ensure_archive_subfolder("video")
      ext = File.extname(local_media_path).presence || ".mp4"
      uploaded_video = @client.upload_media_file(
        local_path: local_media_path,
        name: "#{slug}#{ext}",
        parent_id: video_folder,
        mime_type: "video/mp4"
      )
      result[:drive_video_file_id] = uploaded_video["id"]
      result[:drive_video_url] = uploaded_video["webViewLink"]
    end

    result
  end

  private

  def ensure_archive_subfolder(kind)
    channel_folder_id = find_channel_root_id
    archive_root = @client.find_or_create_folder(name: ROOT_FOLDER_NAME, parent_id: channel_folder_id)
    @client.find_or_create_folder(name: kind, parent_id: archive_root["id"]).fetch("id")
  end

  def find_channel_root_id
    files = @client.list_files(query: "name = '#{PipelineConfigService.channel_dir}' and mimeType = 'application/vnd.google-apps.folder' and trashed = false")
    files.first&.dig("id")
  end

  def extract_m4a!(source_path, dest_path)
    ffmpeg = PipelineConfigService.ffmpeg_bin
    _out, err, status = Open3.capture3(
      ffmpeg, "-hide_banner", "-loglevel", "error", "-y",
      "-i", source_path, "-vn", "-c:a", "aac", "-b:a", "128k", "-movflags", "+faststart", dest_path
    )
    raise "FFmpeg m4a extraction failed: #{err.lines.first.to_s.strip}" unless status.success? && File.file?(dest_path)
  end
end
