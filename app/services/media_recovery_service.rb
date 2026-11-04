# frozen_string_literal: true

require "digest"
require "json"
require "open3"

class MediaRecoveryService
  def queue_hydration!(identifier, path: nil)
    asset = find_asset(identifier)
    source_path = path.presence || asset.file_path.to_s
    raise ArgumentError, "Source file is missing for #{asset.filename}." unless source_path.present? && File.exist?(source_path)
    raise ArgumentError, "Resolve the requested cancellation before retrying." if asset.cancel_requested_at
    raise ArgumentError, "Asset ##{asset.id} already has a YouTube video ID; reconcile it instead of retrying upload." if asset.video_id.present?

    source_size = begin
      File.size(source_path)
    rescue Errno::EDEADLK, Errno::ETIMEDOUT, IOError
      asset.file_size_bytes.to_i
    end
    raise ArgumentError, "Source size is unavailable for #{asset.filename}." unless source_size.positive?

    asset.with_lock do
      asset.reload
      raise ArgumentError, "Resolve the requested cancellation before retrying." if asset.cancel_requested_at
      raise ArgumentError, "Asset ##{asset.id} is already #{asset.status}." unless asset.failed? || asset.blocked?
      raise ArgumentError, "Asset ##{asset.id} already has a YouTube video ID; reconcile it instead of retrying upload." if asset.video_id.present?

      from_status = asset.status
      asset.update!(file_path: source_path, file_size_bytes: source_size, error_message: nil, error_context: nil)
      asset.begin_hydration!
      asset.record_event!("recovery_hydration_queued", from_status: from_status, to_status: "hydrating", details: {
        "source_bytes" => source_size,
        "upload_session_preserved" => asset.youtube_upload_session_url.present?
      })
      HydrateMediaAssetJob.perform_later(asset.id)
    end

    asset
  end

  def inspect_source(identifier, verify: false, expected_md5: nil)
    asset = find_asset(identifier)
    path = asset.file_path.to_s
    exists = path.present? && File.exist?(path)
    size = File.size(path) if exists
    flags = exists ? command_output("stat", "-f", "%Sf", path).to_s.strip : ""
    provider_state = exists ? file_provider_state(path) : {}
    dataless = flags.split(",").include?("dataless") || provider_state["isDownloaded"] == "0"
    available_bytes = available_disk_bytes(path.presence || "/")

    result = {
      asset_id: asset.id,
      status: asset.status,
      filename: asset.filename,
      path: path,
      expected_size_bytes: asset.file_size_bytes,
      actual_size_bytes: size,
      available_disk_bytes: available_bytes,
      provider_state: provider_state,
      storage_state: !exists ? "missing" : (dataless ? "online_only" : "local"),
      container: nil,
      checksum: nil,
      ready: false
    }

    if !exists
      result[:reason] = "Source file is not present at the recorded path."
    elsif dataless
      result[:reason] = "Source is online-only. Retry queues on-demand hydration through the pipeline."
    elsif asset.file_size_bytes.present? && size != asset.file_size_bytes
      result[:reason] = "Local file size differs from the recorded asset size."
    else
      result[:ready] = true
      result[:reason] = "Source is local and its size matches the asset record."
      result[:container] = probe_container(path) if verify
      if verify && result[:container].nil?
        result[:ready] = false
        result[:reason] = "ffprobe could not validate the local media container."
      end
      if expected_md5.present?
        actual_md5 = Digest::MD5.file(path).hexdigest
        result[:checksum] = { algorithm: "MD5", expected: expected_md5.downcase, actual: actual_md5, matches: actual_md5 == expected_md5.downcase }
        unless result[:checksum][:matches]
          result[:ready] = false
          result[:reason] = "Local file checksum does not match the supplied expected MD5."
        end
      end
    end

    result
  end

  private

  def find_asset(identifier)
    asset = if identifier.to_s.match?(/\A\d+\z/)
              MediaAsset.find_by(id: identifier.to_i)
    else
              MediaAsset.find_by(filename: identifier)
    end
    raise ArgumentError, "No media asset matches #{identifier.inspect}." unless asset

    asset
  end

  def file_provider_state(path)
    output = command_output("fileproviderctl", "evaluate", path)
    %w[isDownloaded isDownloading isKeepDownloaded].to_h do |key|
      [key, output[/^\s*#{key}\s*=\s*([^;]+);/, 1]&.strip]
    end.compact
  rescue Errno::ENOENT
    {}
  end

  def available_disk_bytes(path)
    output = command_output("df", "-k", path)
    output.lines.last.to_s.split[3].to_i * 1024
  rescue Errno::ENOENT
    nil
  end

  def probe_container(path)
    stdout, _stderr, status = Open3.capture3(
      "ffprobe", "-v", "error", "-show_entries", "format=duration,size,format_name", "-of", "json", path
    )
    return nil unless status.success?

    JSON.parse(stdout).fetch("format", {}).slice("duration", "size", "format_name")
  rescue Errno::ENOENT, JSON::ParserError
    nil
  end

  def command_output(*command)
    stdout, _stderr, status = Open3.capture3(*command)
    status.success? ? stdout : ""
  end
end
