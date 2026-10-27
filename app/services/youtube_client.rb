# frozen_string_literal: true

require "json"
require "fileutils"
require "digest"
require "net/http"
require "uri"
require "signet/oauth_2/client"

class YoutubeClient
  class QuotaExceededError < StandardError; end

  API_BASE = PipelineConfigService.youtube_api_base
  CREDENTIAL_PATHS = PipelineConfigService.credentials_paths.freeze

  SCOPES = [
    "https://www.googleapis.com/auth/youtube.force-ssl",
    "https://www.googleapis.com/auth/youtube.upload"
  ].freeze

  attr_reader :client_id, :client_secret, :refresh_token, :access_token

  def initialize(opts = {})
    load_credentials(opts)
  end

  def authenticated?
    !@refresh_token.nil? && !@refresh_token.empty?
  end

  def fetch_access_token!
    raise "Missing YouTube OAuth refresh token." unless authenticated?

    client = Signet::OAuth2::Client.new(
      token_credential_uri: "https://oauth2.googleapis.com/token",
      client_id: @client_id,
      client_secret: @client_secret,
      refresh_token: @refresh_token,
      scope: SCOPES
    )
    client.fetch_access_token!
    @access_token = client.access_token
  end

  def get_channel_info
    fetch_access_token! if @access_token.nil?

    uri = URI("#{API_BASE}/channels?part=snippet,contentDetails,statistics&mine=true")
    res = make_request(uri)

    if res.is_a?(Net::HTTPSuccess)
      data = JSON.parse(res.body)
      items = data["items"] || []
      return items.first if items.any?

      raise "No YouTube channel found for authenticated account."
    else
      raise "YouTube API Error: #{res.code} #{res.body}"
    end
  end

  def get_video(video_id)
    fetch_access_token! if @access_token.nil?

    uri = URI("#{API_BASE}/videos?part=snippet,status,contentDetails,statistics&id=#{video_id}")
    res = make_request(uri)

    if res.is_a?(Net::HTTPSuccess)
      data = JSON.parse(res.body)
      items = data["items"] || []
      items.first
    else
      raise "YouTube API Error fetching video #{video_id}: #{res.code} #{res.body}"
    end
  end

  def update_video(video_id, snippet_payload)
    fetch_access_token! if @access_token.nil?

    uri = URI("#{API_BASE}/videos?part=snippet,status")
    body = {
      "id" => video_id,
      "snippet" => snippet_payload["snippet"] || snippet_payload[:snippet],
      "status" => snippet_payload["status"] || snippet_payload[:status]
    }.compact

    res = make_request(uri, method: :put, body: body)
    if res.is_a?(Net::HTTPSuccess)
      YoutubeQuotaService.record_spend!(PipelineConfigService.quota_costs["video_update"] || 50, operation: "update_video")
      JSON.parse(res.body)
    else
      raise "YouTube API Error updating video #{video_id}: #{res.code} #{res.body}"
    end
  end

  def set_video_privacy(video_id, privacy_status)
    fetch_access_token! if @access_token.nil?

    video = get_video(video_id)
    return false unless video

    snippet = video["snippet"] || {}
    desc = snippet["description"].to_s.gsub(/[<>]/, "")
    desc = desc[0...4990].strip + "\n..." if desc.length > 5000

    payload = {
      "snippet" => {
        "title" => snippet["title"].to_s[0...100],
        "description" => desc,
        "categoryId" => snippet["categoryId"] || "28"
      },
      "status" => (video["status"] || {}).merge("privacyStatus" => privacy_status)
    }
    update_video(video_id, payload)
  end

  def get_playlist_items(playlist_id)
    fetch_access_token! if @access_token.nil?

    items = []
    page_token = nil

    loop do
      url = "#{API_BASE}/playlistItems?part=snippet,contentDetails&playlistId=#{playlist_id}&maxResults=50&fields=nextPageToken,items(id,snippet(title,publishedAt,resourceId/videoId),contentDetails/videoId)"
      url += "&pageToken=#{page_token}" if page_token
      uri = URI(url)
      res = make_request(uri)

      if res.is_a?(Net::HTTPSuccess)
        data = JSON.parse(res.body)
        items.concat(data["items"] || [])
        page_token = data["nextPageToken"]
        break unless page_token
      else
        break
      end
    end

    items
  end

  def delete_playlist_item(playlist_item_id)
    fetch_access_token! if @access_token.nil?

    uri = URI("#{API_BASE}/playlistItems?id=#{playlist_item_id}")
    res = make_request(uri, method: :delete)
    if res.is_a?(Net::HTTPSuccess) || res.code.to_i == 204
      YoutubeQuotaService.record_spend!(50, operation: "delete_playlist_item")
      true
    else
      raise "YouTube API Error deleting playlist item #{playlist_item_id} (#{res.code}): #{res.body}"
    end
  end

  def add_playlist_item(playlist_id, video_id)
    fetch_access_token! if @access_token.nil?

    uri = URI("#{API_BASE}/playlistItems?part=snippet")
    body = {
      "snippet" => {
        "playlistId" => playlist_id,
        "resourceId" => {
          "kind" => "youtube#video",
          "videoId" => video_id
        }
      }
    }

    res = make_request(uri, method: :post, body: body)
    if res.is_a?(Net::HTTPSuccess)
      YoutubeQuotaService.record_spend!(PipelineConfigService.quota_costs["playlist_insert"] || 50, operation: "add_playlist_item")
      JSON.parse(res.body)
    else
      raise "YouTube API Error adding item to playlist #{playlist_id} (#{res.code}): #{res.body}"
    end
  end

  def upload_video(file_path, payload, content_type: nil)
    fetch_access_token! if @access_token.nil?

    file_size = File.size(file_path)
    mime_type = content_type || "video/mp4"

    init_uri = URI("https://www.googleapis.com/upload/youtube/v3/videos?uploadType=resumable&part=snippet,status")
    http = Net::HTTP.new(init_uri.host, init_uri.port)
    http.use_ssl = true

    req = Net::HTTP::Post.new(init_uri)
    req["Authorization"] = "Bearer #{@access_token}"
    req["Content-Type"] = "application/json; charset=UTF-8"
    req["X-Upload-Content-Length"] = file_size.to_s
    req["X-Upload-Content-Type"] = mime_type
    req.body = JSON.generate(payload)

    init_res = http.request(req)
    if init_res.code.to_i == 403 && (init_res.body.include?("quota") || init_res.body.include?("exceeded"))
      raise QuotaExceededError, "YouTube upload initiation quota exceeded (HTTP 403): #{init_res.body}"
    end
    unless init_res.code.to_i == 200 && init_res["Location"]
      raise "Failed to initiate resumable upload (#{init_res.code}): #{init_res.body}"
    end

    upload_url = URI(init_res["Location"])
    upload_http = Net::HTTP.new(upload_url.host, upload_url.port)
    upload_http.use_ssl = true
    upload_http.read_timeout = 600

    upload_req = Net::HTTP::Put.new(upload_url)
    upload_req["Content-Type"] = mime_type
    upload_req["Content-Length"] = file_size.to_s

    File.open(file_path, "rb") do |f|
      upload_req.body_stream = f
      upload_res = upload_http.request(upload_req)
      if [200, 201].include?(upload_res.code.to_i)
        YoutubeQuotaService.record_spend!(PipelineConfigService.quota_costs["video_upload"] || 1600, operation: "upload_video")
        return JSON.parse(upload_res.body)
      else
        raise "Failed to upload video chunk (#{upload_res.code}): #{upload_res.body}"
      end
    end
  end

  def upload_caption(video_id, vtt_content, language: "en", name: "English (Human Verified)")
    fetch_access_token! if @access_token.nil?

    metadata = {
      snippet: {
        videoId: video_id,
        language: language,
        name: name,
        isDraft: false
      }
    }

    uri = URI("https://www.googleapis.com/upload/youtube/v3/captions?part=snippet&uploadType=multipart")
    boundary = "----RubyMultipartBoundary#{SecureRandom.hex(8)}"
    body = [
      "--#{boundary}\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n#{metadata.to_json}\r\n",
      "--#{boundary}\r\nContent-Type: text/vtt\r\n\r\n#{vtt_content}\r\n--#{boundary}--\r\n"
    ].join

    req = Net::HTTP::Post.new(uri)
    req["Authorization"] = "Bearer #{@access_token}"
    req["Content-Type"] = "multipart/related; boundary=#{boundary}"
    req.body = body

    http = Net::HTTP.new(uri.host, uri.port)
    http.use_ssl = true
    res = http.request(req)

    if [200, 201].include?(res.code.to_i)
      YoutubeQuotaService.record_spend!(PipelineConfigService.quota_costs["captions_upload"] || 400, operation: "upload_caption")
      JSON.parse(res.body)
    else
      raise "YouTube Caption Upload failed (#{res.code}): #{res.body}"
    end
  end

  private

  def load_credentials(opts)
    @client_id = opts[:client_id] || ENV["YT_CLIENT_ID"]
    @client_secret = opts[:client_secret] || ENV["YT_CLIENT_SECRET"]
    @refresh_token = opts[:refresh_token] || ENV["YT_REFRESH_TOKEN"]

    return if @refresh_token.present? || opts[:load_from_disk] == false

    cred_file = CREDENTIAL_PATHS.find { |p| File.exist?(p) }
    return unless cred_file

    data = JSON.parse(File.read(cred_file)) rescue {}
    @client_id ||= data["client_id"]
    @client_secret ||= data["client_secret"]
    @refresh_token ||= data["refresh_token"]
  end

  def make_request(uri, method: :get, body: nil, retry_auth: true)
    fetch_access_token! if @access_token.nil? && authenticated?

    http = Net::HTTP.new(uri.host, uri.port)
    http.use_ssl = true

    req = case method
    when :post then Net::HTTP::Post.new(uri)
    when :put then Net::HTTP::Put.new(uri)
    when :delete then Net::HTTP::Delete.new(uri)
    else Net::HTTP::Get.new(uri)
    end

    req["Authorization"] = "Bearer #{@access_token}" if @access_token
    req["Content-Type"] = "application/json"
    req.body = JSON.generate(body) if body

    res = http.request(req)
    if res.code.to_i == 403 && (res.body.include?("quota") || res.body.include?("exceeded"))
      raise QuotaExceededError, "YouTube API quota exceeded (HTTP 403): #{res.body}"
    end
    if res.code.to_i == 401 && retry_auth && authenticated?
      fetch_access_token!
      return make_request(uri, method: method, body: body, retry_auth: false)
    end
    res
  end
end
