# frozen_string_literal: true

require "json"
require "net/http"
require "uri"
require "securerandom"
require "signet/oauth_2/client"

class GoogleDriveClient
  API_BASE = PipelineConfigService.google_drive_api_base
  UPLOAD_API_BASE = "https://www.googleapis.com/upload/drive/v3"
  DOCS_API_BASE = "https://docs.googleapis.com/v1"
  SHEETS_API_BASE = "https://sheets.googleapis.com/v4"
  DEFAULT_CREDENTIALS_PATHS = PipelineConfigService.drive_credentials_paths.freeze
  DEDICATED_CREDENTIALS_PATH = File.expand_path("~/.config/just3ws/google_drive_oauth.json")

  DRIVE_SCOPES = [
    "https://www.googleapis.com/auth/drive",
    "https://www.googleapis.com/auth/documents",
    "https://www.googleapis.com/auth/spreadsheets"
  ].freeze

  SHORTCUT_MIME = "application/vnd.google-apps.shortcut"
  FOLDER_MIME = "application/vnd.google-apps.folder"
  GDOC_MIME = "application/vnd.google-apps.document"
  GSHEET_MIME = "application/vnd.google-apps.spreadsheet"

  attr_reader :client_id, :client_secret, :refresh_token, :access_token, :credentials_source_path, :granted_scopes

  def initialize(opts = {})
    load_credentials(opts)
  end

  def authenticated?
    !@refresh_token.nil? && !@refresh_token.empty?
  end

  def drive_authorized?
    return false unless authenticated?
    return true if @credentials_source_path == DEDICATED_CREDENTIALS_PATH
    return true if Array(@granted_scopes).any? { |s| s.to_s.include?("/auth/drive") }

    false
  end

  def build_authorization_url(redirect_uri: "http://localhost:8080", state: nil)
    raise "Missing Google OAuth client_id or client_secret." if @client_id.to_s.empty? || @client_secret.to_s.empty?

    client = Signet::OAuth2::Client.new(
      authorization_uri: "https://accounts.google.com/o/oauth2/v2/auth",
      token_credential_uri: "https://oauth2.googleapis.com/token",
      client_id: @client_id,
      client_secret: @client_secret,
      redirect_uri: redirect_uri,
      scope: DRIVE_SCOPES,
      state: state
    )
    client.authorization_uri(
      access_type: "offline",
      prompt: "consent",
      include_granted_scopes: "true"
    ).to_s
  end

  def exchange_authorization_code!(code, redirect_uri: "http://localhost:8080", save_path: DEDICATED_CREDENTIALS_PATH)
    raise "Missing Google OAuth client_id or client_secret." if @client_id.to_s.empty? || @client_secret.to_s.empty?

    client = Signet::OAuth2::Client.new(
      token_credential_uri: "https://oauth2.googleapis.com/token",
      client_id: @client_id,
      client_secret: @client_secret,
      redirect_uri: redirect_uri,
      scope: DRIVE_SCOPES,
      code: code
    )
    token_response = client.fetch_access_token!
    @access_token = client.access_token
    @refresh_token = client.refresh_token || token_response["refresh_token"] || @refresh_token
    @granted_scopes = DRIVE_SCOPES
    raise "OAuth token response did not include a refresh_token." if @refresh_token.to_s.empty?

    if save_path
      FileUtils.mkdir_p(File.dirname(save_path), mode: 0o700)
      payload = {
        "client_id" => @client_id,
        "client_secret" => @client_secret,
        "refresh_token" => @refresh_token,
        "scopes" => DRIVE_SCOPES,
        "updated_at" => Time.now.utc.iso8601
      }
      tmp = "#{save_path}.#{SecureRandom.hex(6)}.tmp"
      File.write(tmp, JSON.pretty_generate(payload) + "\n", perm: 0o600)
      File.chmod(0o600, tmp)
      File.rename(tmp, save_path)
      @credentials_source_path = save_path
    end
    @access_token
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

  def about
    return nil unless authenticated?

    fetch_access_token! if @access_token.nil?
    uri = URI("#{API_BASE}/about?fields=user(displayName,emailAddress),storageQuota,canCreateDrives")
    res = make_request(uri)
    res.is_a?(Net::HTTPSuccess) ? JSON.parse(res.body) : nil
  rescue StandardError => e
    Rails.logger.warn("GoogleDriveClient#about error: #{e.message}") if defined?(Rails)
    nil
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
      fields: "files(id, name, mimeType, size, md5Checksum, createdTime, modifiedTime, parents, description, properties, appProperties, webViewLink)"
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

    uri = URI("#{API_BASE}/files/#{file_id}?fields=id,name,mimeType,size,md5Checksum,createdTime,modifiedTime,description,properties,appProperties,webViewLink")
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

  def update_file_metadata(file_id, description: nil, app_properties: nil, properties: nil, indexable_text: nil, folder_color_rgb: nil, name: nil)
    fetch_access_token! if @access_token.nil?

    payload = {}
    payload["name"] = name if name.present?
    payload["description"] = description.to_s[0, 10_000] unless description.nil?
    payload["appProperties"] = sanitize_drive_properties(app_properties) if app_properties.is_a?(Hash)
    payload["properties"] = sanitize_drive_properties(properties) if properties.is_a?(Hash)
    payload["folderColorRgb"] = folder_color_rgb if folder_color_rgb.present?
    if indexable_text.present?
      payload["contentHints"] = { "indexableText" => indexable_text.to_s[0, 128_000] }
    end

    uri = URI("#{API_BASE}/files/#{file_id}?fields=id,name,description,appProperties,properties,webViewLink")
    res = make_json_request(:patch, uri, payload)
    res.is_a?(Net::HTTPSuccess) ? JSON.parse(res.body) : nil
  end

  def find_or_create_folder(name:, parent_id: nil, folder_color_rgb: nil, description: nil)
    fetch_access_token! if @access_token.nil?

    escaped = name.to_s.gsub("'", "\\\\'")
    query = "mimeType = '#{FOLDER_MIME}' and name = '#{escaped}'"
    existing = list_files(folder_id: parent_id, query: query, page_size: 5).first
    if existing && existing["id"] && existing["source"] != "local_cloud_storage"
      if folder_color_rgb.present? || description.present?
        update_file_metadata(existing["id"], folder_color_rgb: folder_color_rgb, description: description)
      end
      return existing
    end

    payload = {
      "name" => name,
      "mimeType" => FOLDER_MIME
    }
    payload["parents"] = [parent_id] if parent_id.present?
    payload["folderColorRgb"] = folder_color_rgb if folder_color_rgb.present?
    payload["description"] = description if description.present?

    uri = URI("#{API_BASE}/files?fields=id,name,mimeType,webViewLink")
    res = make_json_request(:post, uri, payload)
    res.is_a?(Net::HTTPSuccess) ? JSON.parse(res.body) : nil
  end

  def create_or_replace_shortcut(name:, target_id:, parent_id:, app_properties: nil)
    fetch_access_token! if @access_token.nil?

    escaped = name.to_s.gsub("'", "\\\\'")
    existing = list_files(folder_id: parent_id, query: "mimeType = '#{SHORTCUT_MIME}' and name = '#{escaped}'", page_size: 10)
    existing.each do |item|
      delete_file(item["id"]) if item["id"] && item["source"] != "local_cloud_storage"
    end

    payload = {
      "name" => name,
      "mimeType" => SHORTCUT_MIME,
      " parents" => [parent_id],
      "parents" => [parent_id],
      "shortcutDetails" => { "targetId" => target_id }
    }
    payload.delete(" parents")
    payload["appProperties"] = sanitize_drive_properties(app_properties) if app_properties.is_a?(Hash)

    uri = URI("#{API_BASE}/files?fields=id,name,mimeType,shortcutDetails,webViewLink")
    res = make_json_request(:post, uri, payload)
    res.is_a?(Net::HTTPSuccess) ? JSON.parse(res.body) : nil
  end

  def delete_file(file_id)
    fetch_access_token! if @access_token.nil?
    uri = URI("#{API_BASE}/files/#{file_id}")
    req = Net::HTTP::Delete.new(uri)
    req["Authorization"] = "Bearer #{@access_token}"
    res = execute_http(uri, req)
    res.is_a?(Net::HTTPSuccess) || res.code.to_i == 204
  end

  def upsert_google_doc(title:, html_content:, parent_id: nil, app_properties: nil, description: nil)
    fetch_access_token! if @access_token.nil?

    escaped = title.to_s.gsub("'", "\\\\'")
    existing = list_files(folder_id: parent_id, query: "mimeType = '#{GDOC_MIME}' and name = '#{escaped}'", page_size: 5).first
    existing_id = existing["id"] if existing && existing["source"] != "local_cloud_storage"

    metadata = {
      "name" => title,
      "mimeType" => GDOC_MIME
    }
    metadata["parents"] = [parent_id] if parent_id.present? && existing_id.nil?
    metadata["description"] = description.to_s[0, 10_000] if description.present?
    metadata["appProperties"] = sanitize_drive_properties(app_properties) if app_properties.is_a?(Hash)

    boundary = "mp_doc_boundary_#{SecureRandom.hex(12)}"
    body = +"--#{boundary}\r\n"
    body << "Content-Type: application/json; charset=UTF-8\r\n\r\n"
    body << JSON.generate(metadata) << "\r\n"
    body << "--#{boundary}\r\n"
    body << "Content-Type: text/html; charset=UTF-8\r\n\r\n"
    body << html_content.to_s << "\r\n"
    body << "--#{boundary}--\r\n"

    uri = if existing_id
            URI("#{UPLOAD_API_BASE}/files/#{existing_id}?uploadType=multipart&fields=id,name,webViewLink,modifiedTime")
    else
            URI("#{UPLOAD_API_BASE}/files?uploadType=multipart&fields=id,name,webViewLink,modifiedTime")
    end
    req = existing_id ? Net::HTTP::Patch.new(uri) : Net::HTTP::Post.new(uri)
    req["Authorization"] = "Bearer #{@access_token}"
    req["Content-Type"] = "multipart/related; boundary=#{boundary}"
    req.body = body

    res = execute_http(uri, req)
    res.is_a?(Net::HTTPSuccess) ? JSON.parse(res.body) : nil
  end

  def get_google_doc(document_id)
    fetch_access_token! if @access_token.nil?
    uri = URI("#{DOCS_API_BASE}/documents/#{document_id}")
    res = make_request(uri)
    res.is_a?(Net::HTTPSuccess) ? JSON.parse(res.body) : nil
  end

  def list_comments(file_id)
    fetch_access_token! if @access_token.nil?
    uri = URI("#{API_BASE}/files/#{file_id}/comments?fields=comments(id,content,resolved,createdTime,author(displayName),quotedFileContent)")
    res = make_request(uri)
    res.is_a?(Net::HTTPSuccess) ? (JSON.parse(res.body)["comments"] || []) : []
  end

  def reply_to_comment(file_id, comment_id, content:, resolve: false)
    fetch_access_token! if @access_token.nil?
    uri = URI("#{API_BASE}/files/#{file_id}/comments/#{comment_id}/replies?fields=id,content,action")
    payload = { "content" => content }
    payload["action"] = "resolve" if resolve
    res = make_json_request(:post, uri, payload)
    res.is_a?(Net::HTTPSuccess) ? JSON.parse(res.body) : nil
  end

  def upsert_command_sheet(title:, parent_id: nil, rows:, sheet_name: "ActiveQueue")
    fetch_access_token! if @access_token.nil?

    escaped = title.to_s.gsub("'", "\\\\'")
    existing = list_files(folder_id: parent_id, query: "mimeType = '#{GSHEET_MIME}' and name = '#{escaped}'", page_size: 5).first
    spreadsheet_id = existing["id"] if existing && existing["source"] != "local_cloud_storage"

    unless spreadsheet_id
      create_meta = { "name" => title, "mimeType" => GSHEET_MIME }
      create_meta["parents"] = [parent_id] if parent_id.present?
      res = make_json_request(:post, URI("#{API_BASE}/files?fields=id,name,webViewLink"), create_meta)
      return nil unless res.is_a?(Net::HTTPSuccess)

      created = JSON.parse(res.body)
      spreadsheet_id = created["id"]
    end

    clear_uri = URI("#{SHEETS_API_BASE}/spreadsheets/#{spreadsheet_id}/values/A1:Z500:clear")
    make_json_request(:post, clear_uri, {})

    update_uri = URI("#{SHEETS_API_BASE}/spreadsheets/#{spreadsheet_id}/values/A1?valueInputOption=USER_ENTERED")
    res = make_json_request(:put, update_uri, { "values" => rows })
    return nil unless res.is_a?(Net::HTTPSuccess)

    get_file_metadata(spreadsheet_id)
  end

  def get_spreadsheet_values(spreadsheet_id, range = "A1:M500")
    fetch_access_token! if @access_token.nil?
    uri = URI("#{SHEETS_API_BASE}/spreadsheets/#{spreadsheet_id}/values/#{URI.encode_www_form_component(range)}")
    res = make_request(uri)
    res.is_a?(Net::HTTPSuccess) ? (JSON.parse(res.body)["values"] || []) : []
  end

  def download_file_chunk(file_id, start_byte:, end_byte:)
    fetch_access_token! if @access_token.nil?

    uri = URI("#{API_BASE}/files/#{file_id}?alt=media")
    req = Net::HTTP::Get.new(uri)
    req["Authorization"] = "Bearer #{@access_token}"
    req["Range"] = "bytes=#{start_byte}-#{end_byte}"

    res = execute_http(uri, req)
    if res.is_a?(Net::HTTPSuccess) || res.code.to_i == 206
      res.body
    else
      raise "Chunk download failed: HTTP #{res.code} #{res.body}"
    end
  end

  def local_cloud_storage_root
    gdrive_pattern = File.join(PipelineConfigService.cloud_root_pattern, PipelineConfigService.channel_dir)
    Dir.glob(gdrive_pattern).first
  end

  def upload_media_file(local_path:, name:, parent_id:, mime_type: "application/octet-stream")
    fetch_access_token! if @access_token.nil?
    raise ArgumentError, "File not found: #{local_path}" unless File.file?(local_path)

    total_bytes = File.size(local_path)
    init_uri = URI("https://www.googleapis.com/upload/drive/v3/files?uploadType=resumable&fields=id,name,webViewLink")
    init_req = Net::HTTP::Post.new(init_uri)
    init_req["Authorization"] = "Bearer #{@access_token}"
    init_req["Content-Type"] = "application/json; charset=UTF-8"
    init_req["X-Upload-Content-Type"] = mime_type
    init_req["X-Upload-Content-Length"] = total_bytes.to_s
    init_req.body = JSON.generate({ name: name, parents: [parent_id].compact })

    init_res = execute_http(init_uri, init_req)
    raise "Drive upload init failed: HTTP #{init_res.code} #{init_res.body}" unless init_res.is_a?(Net::HTTPSuccess)

    session_uri = URI(init_res["location"])
    chunk_size = 8 * 1024 * 1024
    offset = 0
    final_res = nil

    File.open(local_path, "rb") do |file|
      while offset < total_bytes
        chunk = file.read(chunk_size)
        break if chunk.nil? || chunk.empty?

        end_byte = offset + chunk.bytesize - 1
        put_req = Net::HTTP::Put.new(session_uri)
        put_req["Content-Type"] = mime_type
        put_req["Content-Length"] = chunk.bytesize.to_s
        put_req["Content-Range"] = "bytes #{offset}-#{end_byte}/#{total_bytes}"
        put_req.body = chunk

        final_res = execute_http(session_uri, put_req)
        code = final_res.code.to_i
        raise "Drive chunk upload failed: HTTP #{code} #{final_res.body}" unless [200, 201, 308].include?(code)

        offset += chunk.bytesize
      end
    end

    JSON.parse(final_res.body)
  end

  private

  def sanitize_drive_properties(hash)
    hash.to_h.each_with_object({}) do |(k, v), acc|
      key = k.to_s.strip[0, 40]
      next if key.empty?

      val = v.to_s.strip
      # Drive API limits key+value in appProperties to 124 UTF-8 bytes combined
      max_val_bytes = [120 - key.bytesize, 10].max
      acc[key] = val.byteslice(0, max_val_bytes)
    end
  end

  def load_credentials(opts)
    candidate_paths = ([DEDICATED_CREDENTIALS_PATH] + DEFAULT_CREDENTIALS_PATHS).uniq
    path = opts[:credentials_path] || candidate_paths.find { |p| File.exist?(p) }
    if path && File.exist?(path)
      data = JSON.parse(File.read(path))
      @client_id = data["client_id"]
      @client_secret = data["client_secret"]
      @refresh_token = data["refresh_token"]
      @granted_scopes = data["scopes"] || data["scope"]
      @credentials_source_path = File.expand_path(path)
    end

    @client_id = opts[:client_id] if opts.key?(:client_id)
    @client_secret = opts[:client_secret] if opts.key?(:client_secret)
    @refresh_token = opts[:refresh_token] if opts.key?(:refresh_token)
    @granted_scopes = opts[:scopes] if opts.key?(:scopes)
  end

  def make_request(uri)
    req = Net::HTTP::Get.new(uri)
    req["Authorization"] = "Bearer #{@access_token}"
    req["Accept"] = "application/json"
    execute_http(uri, req)
  end

  def make_json_request(method, uri, payload)
    klass = case method
    when :post then Net::HTTP::Post
    when :patch then Net::HTTP::Patch
    when :put then Net::HTTP::Put
    else raise ArgumentError, "Unsupported HTTP method: #{method}"
    end
    req = klass.new(uri)
    req["Authorization"] = "Bearer #{@access_token}"
    req["Accept"] = "application/json"
    req["Content-Type"] = "application/json; charset=UTF-8"
    req.body = JSON.generate(payload)
    execute_http(uri, req)
  end

  def execute_http(uri, req)
    http = Net::HTTP.new(uri.host, uri.port)
    http.use_ssl = true
    http.open_timeout = 10
    http.read_timeout = 30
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
