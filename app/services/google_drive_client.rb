# frozen_string_literal: true

require "json"
require "net/http"
require "uri"
require "signet/oauth_2/client"

class GoogleDriveClient
  API_BASE = "https://www.googleapis.com/drive/v3"
  DEFAULT_CREDENTIALS_PATHS = [
    ENV["GOOGLE_DRIVE_CREDENTIALS_PATH"],
    ENV["YT_CREDENTIALS_PATH"],
    Rails.root.join(".credentials/google_drive_oauth.json").to_s,
    Rails.root.join(".credentials/youtube_oauth.json").to_s,
    "/Users/mike/github.com/just3ws/just3ws.github.io/.credentials/youtube_oauth.json"
  ].compact.freeze

  DRIVE_SCOPES = [
    "https://www.googleapis.com/auth/drive.readonly",
    "https://www.googleapis.com/auth/drive.metadata.readonly"
  ].freeze

  attr_reader :client_id, :client_secret, :refresh_token, :access_token

  def initialize(opts = {})
    load_credentials(opts)
  end

  def authenticated?
    !@refresh_token.nil? && !@refresh_token.empty?
  end

  def fetch_access_token!
    raise "Missing Google Drive OAuth refresh token." unless authenticated?

    client = Signet::OAuth2::Client.new(
      token_credential_uri: "https://oauth2.googleapis.com/token",
      client_id: @client_id,
      client_secret: @client_secret,
      refresh_token: @refresh_token,
      scope: DRIVE_SCOPES
    )
    client.fetch_access_token!
    @access_token = client.access_token
  end

  def list_files(folder_id: nil, query: nil, page_size: 100)
    unless authenticated?
      return local_fallback_files(folder_id: folder_id)
    end

    fetch_access_token! if @access_token.nil?

    q_parts = ["trashed = false"]
    q_parts << "'#{folder_id}' in parents" if folder_id.present?
    q_parts << query if query.present?

    uri = URI("#{API_BASE}/files")
    params = {
      q: q_parts.join(" and "),
      pageSize: page_size,
      fields: "files(id, name, mimeType, size, md5Checksum, createdTime, modifiedTime, parents)"
    }
    uri.query = URI.encode_www_form(params)

    res = make_request(uri)
    if res.is_a?(Net::HTTPSuccess)
      data = JSON.parse(res.body)
      data["files"] || []
    else
      Rails.logger.warn("GoogleDriveClient#list_files failed: #{res.code} #{res.body}, falling back to local files.")
      local_fallback_files(folder_id: folder_id)
    end
  rescue StandardError => e
    Rails.logger.warn("GoogleDriveClient#list_files error: #{e.message}, falling back to local files.")
    local_fallback_files(folder_id: folder_id)
  end

  def get_file_metadata(file_id)
    unless authenticated?
      return local_fallback_metadata(file_id)
    end

    fetch_access_token! if @access_token.nil?

    uri = URI("#{API_BASE}/files/#{file_id}?fields=id,name,mimeType,size,md5Checksum,createdTime,modifiedTime")
    res = make_request(uri)

    if res.is_a?(Net::HTTPSuccess)
      JSON.parse(res.body)
    else
      nil
    end
  rescue StandardError => e
    Rails.logger.warn("GoogleDriveClient#get_file_metadata error: #{e.message}")
    local_fallback_metadata(file_id)
  end

  def download_file_chunk(file_id, start_byte:, end_byte:)
    fetch_access_token! if @access_token.nil?

    uri = URI("#{API_BASE}/files/#{file_id}?alt=media")
    req = Net::HTTP::Get.new(uri)
    req["Authorization"] = "Bearer #{@access_token}"
    req["Range"] = "bytes=#{start_byte}-#{end_byte}"

    http = Net::HTTP.new(uri.host, uri.port)
    http.use_ssl = true
    res = http.request(req)

    if res.is_a?(Net::HTTPSuccess) || res.code.to_i == 206
      res.body
    else
      raise "Chunk download failed: HTTP #{res.code} #{res.body}"
    end
  end

  def local_cloud_storage_root
    gdrive_pattern = File.expand_path("~/Library/CloudStorage/GoogleDrive-*/My Drive/Media Intake/whoistechcmty")
    Dir.glob(gdrive_pattern).first
  end

  private

  def load_credentials(opts)
    path = opts[:credentials_path] || DEFAULT_CREDENTIALS_PATHS.find { |p| File.exist?(p) }
    if path && File.exist?(path)
      data = JSON.parse(File.read(path))
      @client_id = data["client_id"]
      @client_secret = data["client_secret"]
      @refresh_token = data["refresh_token"]
    end

    @client_id = opts[:client_id] if opts[:client_id]
    @client_secret = opts[:client_secret] if opts[:client_secret]
    @refresh_token = opts[:refresh_token] if opts[:refresh_token]
  end

  def make_request(uri)
    req = Net::HTTP::Get.new(uri)
    req["Authorization"] = "Bearer #{@access_token}"
    req["Accept"] = "application/json"

    http = Net::HTTP.new(uri.host, uri.port)
    http.use_ssl = true
    http.request(req)
  end

  def local_fallback_files(folder_id: nil)
    root = local_cloud_storage_root
    return [] unless root && Dir.exist?(root)

    search_dir = folder_id.present? ? File.join(root, folder_id) : root
    return [] unless Dir.exist?(search_dir)

    Dir.glob(File.join(search_dir, "**/*")).select { |f| File.file?(f) }.map do |path|
      stat = File.stat(path)
      {
        "id" => path,
        "name" => File.basename(path),
        "size" => stat.size,
        "modifiedTime" => stat.mtime.iso8601,
        "local_path" => path,
        "source" => "local_cloud_storage"
      }
    end
  end

  def local_fallback_metadata(path)
    return nil unless path.present? && File.exist?(path)

    stat = File.stat(path)
    {
      "id" => path,
      "name" => File.basename(path),
      "size" => stat.size,
      "modifiedTime" => stat.mtime.iso8601,
      "local_path" => path,
      "source" => "local_cloud_storage"
    }
  end
end
