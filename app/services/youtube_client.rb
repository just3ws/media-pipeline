# frozen_string_literal: true

require "json"
require "fileutils"
require "digest"
require "net/http"
require "uri"
require "signet/oauth_2/client"

class YoutubeClient
  RESUMABLE_UPLOAD_CHUNK_BYTES = 8 * 1024 * 1024
  API_OPEN_TIMEOUT_SECONDS = 10
  API_READ_TIMEOUT_SECONDS = 30
  API_WRITE_TIMEOUT_SECONDS = 30
  VIDEO_CACHE_TTL = 1.hour
  PLAYLIST_CACHE_TTL = 15.minutes
  class QuotaExceededError < StandardError; end
  class UploadSessionExpiredError < StandardError; end

  API_BASE = PipelineConfigService.youtube_api_base
  CREDENTIAL_PATHS = PipelineConfigService.credentials_paths.freeze

  SCOPES = [
    "https://www.googleapis.com/auth/youtube.force-ssl",
    "https://www.googleapis.com/auth/youtube.upload"
  ].freeze

  attr_reader :client_id, :client_secret, :refresh_token, :access_token

  def initialize(opts = {})
    @video_cache = {}
    load_credentials(opts)
  end

  def authenticated?
    !@refresh_token.nil? && !@refresh_token.empty?
  end

  def fetch_access_token!
    raise "Missing YouTube OAuth refresh token." unless authenticated?

    start_time = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    status_code = nil
    error_msg = nil
    begin
      client = Signet::OAuth2::Client.new(
        token_credential_uri: "https://oauth2.googleapis.com/token",
        client_id: @client_id,
        client_secret: @client_secret,
        refresh_token: @refresh_token,
        scope: SCOPES
      )
      client.fetch_access_token!
      @access_token = client.access_token
      status_code = 200
      @access_token
    rescue StandardError => e
      error_msg = e.message
      status_code = 400
      raise
    ensure
      duration_ms = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - start_time) * 1000.0).round(1)
      YoutubeRequestLoggerService.log_request(
        method: "POST",
        url: "https://oauth2.googleapis.com/token",
        operation: "refresh_token",
        status_code: status_code,
        duration_ms: duration_ms,
        quota_cost: 0,
        request_summary: { scope: SCOPES.join(", ") },
        response_summary: error_msg ? { error: error_msg } : { access_token_present: @access_token.present? },
        error: error_msg
      )
    end
  end

  def get_channel_info
    fetch_access_token! if @access_token.nil?

    uri = URI("#{API_BASE}/channels?part=snippet,contentDetails,statistics&mine=true")
    res = make_request(uri, operation: "get_channel_info", quota_cost: 1, request_summary: { mine: true })

    if res.is_a?(Net::HTTPSuccess)
      YoutubeQuotaService.record_spend!(PipelineConfigService.quota_costs["channel_lookup"] || 1, operation: "get_channel_info")
      data = JSON.parse(res.body)
      items = data["items"] || []
      return items.first if items.any?

      raise "No YouTube channel found for authenticated account."
    else
      raise "YouTube API Error: #{res.code} #{res.body}"
    end
  end

  def get_video(video_id, force_refresh: false)
    unless force_refresh
      return @video_cache[video_id] if @video_cache.key?(video_id)

      cached = read_shared_cache(video_cache_key(video_id))
      if cached.is_a?(Hash)
        @video_cache[video_id] = cached
        return cached
      end
    end

    fetch_access_token! if @access_token.nil?

    uri = URI("#{API_BASE}/videos?part=snippet,status,contentDetails,statistics&id=#{video_id}")
    res = make_request(uri, operation: "get_video", quota_cost: 1, request_summary: { video_id: video_id })

    if res.is_a?(Net::HTTPSuccess)
      YoutubeQuotaService.record_spend!(PipelineConfigService.quota_costs["video_lookup"] || 1, operation: "get_video")
      data = JSON.parse(res.body)
      items = data["items"] || []
      video = items.first
      cache_and_persist_video(video_id, video) if video
      video
    else
      raise "YouTube API Error fetching video #{video_id}: #{res.code} #{res.body}"
    end
  end

  def get_videos(video_ids, force_refresh: false)
    ids = video_ids.compact.uniq
    return [] if ids.empty?

    unless force_refresh
      ids.each do |id|
        next if @video_cache.key?(id)

        cached = read_shared_cache(video_cache_key(id))
        @video_cache[id] = cached if cached.is_a?(Hash)
      end
    end

    missing_ids = force_refresh ? ids : ids.reject { |id| @video_cache.key?(id) }

    if missing_ids.any?
      fetch_access_token! if @access_token.nil?

      missing_ids.each_slice(50) do |batch|
        query = URI.encode_www_form(
          part: "snippet,status,contentDetails,statistics",
          id: batch.join(",")
        )
        uri = URI("#{API_BASE}/videos?#{query}")
        response = make_request(
          uri,
          operation: "get_videos",
          quota_cost: PipelineConfigService.quota_costs["video_batch_lookup"] || 1,
          request_summary: { video_ids: batch }
        )
        raise "YouTube API Error fetching video batch (#{response.code}): #{response.body}" unless response.is_a?(Net::HTTPSuccess)

        YoutubeQuotaService.record_spend!(PipelineConfigService.quota_costs["video_batch_lookup"] || 1, operation: "get_videos")
        JSON.parse(response.body).fetch("items", []).each do |item|
          cache_and_persist_video(item["id"], item) if item["id"].present?
        end
      end
    end

    ids.filter_map { |id| @video_cache[id] }
  end

  def get_comment_threads(video_id, max_results: 20)
    return [] if video_id.blank?

    fetch_access_token! if @access_token.nil?
    query = URI.encode_www_form(
      part: "snippet",
      videoId: video_id,
      maxResults: max_results,
      order: "relevance",
      textFormat: "plainText"
    )
    uri = URI("#{API_BASE}/commentThreads?#{query}")
    response = make_request(
      uri,
      operation: "get_comment_threads",
      quota_cost: 1,
      request_summary: { video_id: video_id }
    )
    YoutubeQuotaService.record_spend!(1, operation: "get_comment_threads")
    return [] if response.code.to_i == 403 || response.code.to_i == 404
    raise "YouTube API Error fetching comment threads (#{response.code}): #{response.body}" unless response.is_a?(Net::HTTPSuccess)

    JSON.parse(response.body).fetch("items", []).filter_map do |item|
      snippet = item.dig("snippet", "topLevelComment", "snippet")
      next unless snippet

      {
        "id" => item["id"],
        "author" => snippet["authorDisplayName"],
        "text" => snippet["textDisplay"].to_s,
        "like_count" => snippet["likeCount"].to_i,
        "published_at" => snippet["publishedAt"]
      }
    end
  end

  def update_video(video_id, snippet_payload)
    fetch_access_token! if @access_token.nil?

    body = {
      "id" => video_id,
      "snippet" => snippet_payload["snippet"] || snippet_payload[:snippet],
      "status" => snippet_payload["status"] || snippet_payload[:status],
      "recordingDetails" => snippet_payload["recordingDetails"] || snippet_payload[:recordingDetails]
    }.compact
    parts = body.keys.reject { |key| key == "id" }.join(",")
    uri = URI("#{API_BASE}/videos?part=#{parts}")

    cost = PipelineConfigService.quota_costs["video_update"] || 50
    res = make_request(
      uri,
      method: :put,
      body: body,
      operation: "update_video",
      quota_cost: cost,
      request_summary: { video_id: video_id, title: body.dig("snippet", "title") }
    )
    if res.is_a?(Net::HTTPSuccess)
      YoutubeQuotaService.record_spend!(cost, operation: "update_video")
      parsed = JSON.parse(res.body)
      cache_and_persist_video(video_id, parsed) if parsed.is_a?(Hash) && parsed["id"].present?
      parsed
    else
      raise "YouTube API Error updating video #{video_id}: #{res.code} #{res.body}"
    end
  end

  def set_video_privacy(video_id, privacy_status)
    fetch_access_token! if @access_token.nil?

    video = get_video(video_id)
    return false unless video

    # Skip the 50-unit videos.update write when remote privacy already matches.
    return video if video.dig("status", "privacyStatus").to_s == privacy_status.to_s

    status = (video["status"] || {}).dup
    status["privacyStatus"] = privacy_status
    status.delete("publishAt") unless privacy_status.to_s == "private"
    payload = {
      "status" => status
    }
    update_video(video_id, payload)
  end

  def get_playlist_items(playlist_id, force_refresh: false)
    unless force_refresh
      cached = read_shared_cache(playlist_items_cache_key(playlist_id))
      return cached if cached.is_a?(Array)
    end

    fetch_access_token! if @access_token.nil?

    items = []
    page_token = nil

    loop do
      url = "#{API_BASE}/playlistItems?part=snippet,contentDetails&playlistId=#{playlist_id}&maxResults=50&fields=nextPageToken,items(id,snippet(title,publishedAt,resourceId/videoId),contentDetails/videoId)"
      url += "&pageToken=#{page_token}" if page_token
      uri = URI(url)
      res = make_request(
        uri,
        operation: "get_playlist_items",
        quota_cost: 1,
        request_summary: { playlist_id: playlist_id, page_token: page_token }
      )

      if res.is_a?(Net::HTTPSuccess)
        YoutubeQuotaService.record_spend!(PipelineConfigService.quota_costs["playlist_items_lookup"] || 1, operation: "get_playlist_items")
        data = JSON.parse(res.body)
        items.concat(data["items"] || [])
        page_token = data["nextPageToken"]
        break unless page_token
      else
        break
      end
    end

    write_shared_cache(playlist_items_cache_key(playlist_id), items, expires_in: PLAYLIST_CACHE_TTL)
    items
  end

  def get_playlists
    fetch_access_token! if @access_token.nil?

    items = []
    page_token = nil
    loop do
      params = { part: "snippet,status", mine: true, maxResults: 50 }
      params[:pageToken] = page_token if page_token
      query = URI.encode_www_form(params)
      uri = URI("#{API_BASE}/playlists?#{query}")
      list_cost = PipelineConfigService.quota_costs["playlist_list"] || 1
      response = make_request(uri, operation: "get_playlists", quota_cost: list_cost, request_summary: { mine: true, page_token: page_token })
      raise "YouTube API Error listing playlists (#{response.code}): #{response.body}" unless response.is_a?(Net::HTTPSuccess)

      data = JSON.parse(response.body)
      YoutubeQuotaService.record_spend!(list_cost, operation: "get_playlists")
      items.concat(data["items"] || [])
      page_token = data["nextPageToken"]
      break unless page_token
    end
    items
  end

  def update_playlist_description(playlist, description:)
    fetch_access_token! if @access_token.nil?

    playlist_id = playlist.fetch("id")
    current_snippet = playlist.fetch("snippet", {})
    snippet = current_snippet.slice("title", "defaultLanguage", "tags")
    snippet["description"] = description
    uri = URI("#{API_BASE}/playlists?part=snippet")
    response = make_request(
      uri,
      method: :put,
      body: { "id" => playlist_id, "snippet" => snippet },
      operation: "update_playlist_description",
      quota_cost: PipelineConfigService.quota_costs["playlist_update"] || 50,
      request_summary: { playlist_id: playlist_id }
    )
    raise "YouTube API Error updating playlist #{playlist_id} (#{response.code}): #{response.body}" unless response.is_a?(Net::HTTPSuccess)

    YoutubeQuotaService.record_spend!(PipelineConfigService.quota_costs["playlist_update"] || 50, operation: "update_playlist_description")
    JSON.parse(response.body)
  end

  def create_public_playlist(title:, description:)
    fetch_access_token! if @access_token.nil?
    cost = PipelineConfigService.quota_costs["playlist_insert"] || 50
    uri = URI("#{API_BASE}/playlists?part=snippet,status")
    response = make_request(
      uri,
      method: :post,
      body: { snippet: { title: title, description: description }, status: { privacyStatus: "public" } },
      operation: "create_playlist",
      quota_cost: cost,
      request_summary: { title: title, privacy_status: "public" }
    )
    raise "YouTube API Error creating playlist (#{response.code}): #{response.body}" unless response.is_a?(Net::HTTPSuccess)

    YoutubeQuotaService.record_spend!(cost, operation: "create_playlist")
    JSON.parse(response.body)
  end

  def playlist_contains_video?(playlist_id, video_id)
    fetch_access_token! if @access_token.nil?

    query = URI.encode_www_form(
      part: "contentDetails,snippet",
      playlistId: playlist_id,
      videoId: video_id,
      maxResults: 1,
      fields: "items(contentDetails/videoId,snippet/resourceId/videoId)"
    )
    uri = URI("#{API_BASE}/playlistItems?#{query}")
    cost = PipelineConfigService.quota_costs["playlist_lookup"] || 1
    response = make_request(
      uri,
      operation: "playlist_contains_video",
      quota_cost: cost,
      request_summary: { playlist_id: playlist_id, video_id: video_id }
    )
    raise "YouTube API Error checking playlist #{playlist_id} for video #{video_id} (#{response.code}): #{response.body}" unless response.is_a?(Net::HTTPSuccess)

    YoutubeQuotaService.record_spend!(cost, operation: "playlist_contains_video")
    data = JSON.parse(response.body)
    Array(data["items"]).any? do |item|
      item.dig("contentDetails", "videoId") == video_id || item.dig("snippet", "resourceId", "videoId") == video_id
    end
  end

  # Returns the playlistItem id linking video_id into playlist_id, or nil.
  def find_playlist_item_id(playlist_id, video_id)
    fetch_access_token! if @access_token.nil?

    query = URI.encode_www_form(
      part: "id,snippet",
      playlistId: playlist_id,
      videoId: video_id,
      maxResults: 1,
      fields: "items(id,snippet/resourceId/videoId)"
    )
    uri = URI("#{API_BASE}/playlistItems?#{query}")
    cost = PipelineConfigService.quota_costs["playlist_lookup"] || 1
    response = make_request(
      uri,
      operation: "find_playlist_item",
      quota_cost: cost,
      request_summary: { playlist_id: playlist_id, video_id: video_id }
    )
    raise "YouTube API Error finding playlist item in #{playlist_id} for video #{video_id} (#{response.code}): #{response.body}" unless response.is_a?(Net::HTTPSuccess)

    YoutubeQuotaService.record_spend!(cost, operation: "find_playlist_item")
    item = Array(JSON.parse(response.body)["items"]).find { |entry| entry.dig("snippet", "resourceId", "videoId") == video_id }
    item&.fetch("id", nil)
  end

  def delete_playlist_item(playlist_item_id)
    fetch_access_token! if @access_token.nil?

    uri = URI("#{API_BASE}/playlistItems?id=#{playlist_item_id}")
    res = make_request(
      uri,
      method: :delete,
      operation: "delete_playlist_item",
      quota_cost: 50,
      request_summary: { playlist_item_id: playlist_item_id }
    )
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

    cost = PipelineConfigService.quota_costs["playlist_insert"] || 50
    res = make_request(
      uri,
      method: :post,
      body: body,
      operation: "add_playlist_item",
      quota_cost: cost,
      request_summary: { playlist_id: playlist_id, video_id: video_id }
    )
    if res.is_a?(Net::HTTPSuccess)
      YoutubeQuotaService.record_spend!(cost, operation: "add_playlist_item")
      delete_shared_cache(playlist_items_cache_key(playlist_id))
      YoutubeDatalakeSyncService.record_playlist_membership!(playlist_id, video_id, action: :add)
      JSON.parse(res.body)
    else
      raise "YouTube API Error adding item to playlist #{playlist_id} (#{res.code}): #{res.body}"
    end
  end

  def list_live_streams
    fetch_access_token! if @access_token.nil?

    uri = URI("#{API_BASE}/liveStreams?part=snippet,cdn,status&mine=true")
    res = make_request(uri, operation: "list_live_streams", quota_cost: 1, request_summary: { mine: true })
    if res.is_a?(Net::HTTPSuccess)
      YoutubeQuotaService.record_spend!(1, operation: "list_live_streams")
      JSON.parse(res.body).fetch("items", [])
    else
      raise "YouTube API Error listing live streams (#{res.code}): #{res.body}"
    end
  end

  def list_live_broadcasts(status: "upcoming")
    fetch_access_token! if @access_token.nil?

    query = URI.encode_www_form(
      part: "snippet,status,contentDetails",
      broadcastStatus: status
    )
    uri = URI("#{API_BASE}/liveBroadcasts?#{query}")
    res = make_request(uri, operation: "list_live_broadcasts", quota_cost: 1, request_summary: { status: status })
    if res.is_a?(Net::HTTPSuccess)
      YoutubeQuotaService.record_spend!(1, operation: "list_live_broadcasts")
      JSON.parse(res.body).fetch("items", [])
    else
      raise "YouTube API Error listing live broadcasts (#{res.code}): #{res.body}"
    end
  end

  def create_live_broadcast(
    title:,
    description: "",
    scheduled_start_time:,
    privacy_status: "unlisted",
    enable_auto_start: true,
    enable_auto_stop: true,
    latency_preference: "low",
    enable_dvr: true,
    made_for_kids: false
  )
    fetch_access_token! if @access_token.nil?

    uri = URI("#{API_BASE}/liveBroadcasts?part=snippet,status,contentDetails")
    body = {
      "snippet" => {
        "title" => title,
        "description" => description,
        "scheduledStartTime" => scheduled_start_time
      },
      "status" => {
        "privacyStatus" => privacy_status,
        "selfDeclaredMadeForKids" => made_for_kids
      },
      "contentDetails" => {
        "enableAutoStart" => enable_auto_start,
        "enableAutoStop" => enable_auto_stop,
        "enableDvr" => enable_dvr,
        "latencyPreference" => latency_preference
      }
    }

    res = make_request(
      uri,
      method: :post,
      body: body,
      operation: "create_live_broadcast",
      quota_cost: 50,
      request_summary: { title: title, privacy_status: privacy_status }
    )
    if res.is_a?(Net::HTTPSuccess)
      YoutubeQuotaService.record_spend!(50, operation: "create_live_broadcast")
      JSON.parse(res.body)
    else
      raise "YouTube API Error creating live broadcast (#{res.code}): #{res.body}"
    end
  end

  def bind_live_broadcast(broadcast_id:, stream_id:)
    fetch_access_token! if @access_token.nil?

    query = URI.encode_www_form(
      id: broadcast_id,
      part: "id,snippet,contentDetails,status",
      streamId: stream_id
    )
    uri = URI("#{API_BASE}/liveBroadcasts/bind?#{query}")
    res = make_request(
      uri,
      method: :post,
      operation: "bind_live_broadcast",
      quota_cost: 50,
      request_summary: { broadcast_id: broadcast_id, stream_id: stream_id }
    )
    if res.is_a?(Net::HTTPSuccess)
      YoutubeQuotaService.record_spend!(50, operation: "bind_live_broadcast")
      JSON.parse(res.body)
    else
      raise "YouTube API Error binding live broadcast #{broadcast_id} (#{res.code}): #{res.body}"
    end
  end

  def delete_live_broadcast(broadcast_id)
    fetch_access_token! if @access_token.nil?

    uri = URI("#{API_BASE}/liveBroadcasts?id=#{URI.encode_www_form_component(broadcast_id)}")
    res = make_request(
      uri,
      method: :delete,
      operation: "delete_live_broadcast",
      quota_cost: 50,
      request_summary: { broadcast_id: broadcast_id }
    )
    if res.is_a?(Net::HTTPSuccess)
      YoutubeQuotaService.record_spend!(50, operation: "delete_live_broadcast")
      true
    else
      raise "YouTube API Error deleting live broadcast #{broadcast_id} (#{res.code}): #{res.body}"
    end
  end

  def delete_video(video_id)
    fetch_access_token! if @access_token.nil?

    uri = URI("#{API_BASE}/videos?id=#{URI.encode_www_form_component(video_id)}")
    res = make_request(
      uri,
      method: :delete,
      operation: "delete_video",
      quota_cost: 50,
      request_summary: { video_id: video_id }
    )
    if res.is_a?(Net::HTTPSuccess)
      YoutubeQuotaService.record_spend!(50, operation: "delete_video")
      delete_shared_cache(video_cache_key(video_id))
      @video_cache.delete(video_id)
      true
    else
      raise "YouTube API Error deleting video #{video_id} (#{res.code}): #{res.body}"
    end
  end

  def upload_video(file_path, payload, content_type: nil, session_url: nil, on_progress: nil)
    fetch_access_token! if @access_token.nil?

    file_size = File.size(file_path)
    mime_type = content_type || "video/mp4"

    init_uri = URI("https://www.googleapis.com/upload/youtube/v3/videos?uploadType=resumable&part=snippet,status")
    init_res = nil
    if session_url.blank?
      http = Net::HTTP.new(init_uri.host, init_uri.port)
      http.use_ssl = true

      req = Net::HTTP::Post.new(init_uri)
      req["Authorization"] = "Bearer #{@access_token}"
      req["Content-Type"] = "application/json; charset=UTF-8"
      req["X-Upload-Content-Length"] = file_size.to_s
      req["X-Upload-Content-Type"] = mime_type
      upload_payload = payload.dup
      status = (upload_payload["status"] || upload_payload[:status] || {}).dup
      status["embeddable"] = true unless status.key?("embeddable") || status.key?(:embeddable)
      upload_payload["status"] = status
      upload_payload.delete(:status)
      req.body = JSON.generate(upload_payload)

      init_start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      init_error = nil
      begin
        init_res = http.request(req)
        # The separate insert-call quota is consumed by the API attempt even
        # when YouTube rejects the request after receiving it.
        YoutubeQuotaService.record_video_upload_call! if init_res
        if init_res.code.to_i == 403 && (init_res.body.include?("quota") || init_res.body.include?("exceeded"))
          raise QuotaExceededError, "YouTube upload initiation quota exceeded (HTTP 403): #{init_res.body}"
        end
        unless init_res.code.to_i == 200 && init_res["Location"]
          raise "Failed to initiate resumable upload (#{init_res.code}): #{init_res.body}"
        end
      rescue StandardError => e
        init_error = e.message
        raise
      ensure
        init_ms = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - init_start) * 1000.0).round(1)
        YoutubeRequestLoggerService.log_request(
          method: "POST",
          url: init_uri.to_s,
          operation: "upload_video_init",
          status_code: init_res&.code&.to_i,
          duration_ms: init_ms,
          quota_cost: 0,
          request_body_size: req.body&.bytesize,
          request_summary: {
            file_size_mb: (file_size / (1024.0 * 1024.0)).round(2),
            title: payload.dig("snippet", "title"),
            quota_bucket: "video_insert_calls",
            quota_calls: init_res ? 1 : 0
          },
          response_summary: init_res&.code.to_i == 200 ? { location_acquired: true } : { error: init_res&.body&.slice(0, 200) },
          error: init_error
        )
      end
    end

    upload_url = URI(session_url.presence || init_res["Location"])
    yield upload_url.to_s if block_given? && session_url.blank?
    unless upload_url.scheme == "https" && upload_url.host == init_uri.host
      raise "Invalid YouTube resumable upload session URL"
    end
    upload_http = Net::HTTP.new(upload_url.host, upload_url.port)
    upload_http.use_ssl = true
    upload_http.open_timeout = 30
    upload_http.write_timeout = 300
    upload_http.read_timeout = 600
    status = session_url.present? ? resumable_upload_offset(upload_http, upload_url, file_size) : 0
    if status.is_a?(Net::HTTPResponse) && [200, 201].include?(status.code.to_i)
      notify_upload_progress(on_progress, file_size, file_size, complete: true)
      return JSON.parse(status.body)
    elsif status == :expired
      raise UploadSessionExpiredError,
            "YouTube resumable upload session expired; outcome is ambiguous. Use 'mp reconcile upload' after checking YouTube Studio before starting another upload."
    end
    offset = status
    notify_upload_progress(on_progress, offset, file_size) if offset.positive?
    chunk_attempts = 0
    transient_errors = [
      Errno::ECONNRESET, Errno::EPIPE, EOFError,
      Net::OpenTimeout, Net::ReadTimeout, OpenSSL::SSL::SSLError
    ].freeze
    transient_http_codes = [408, 500, 502, 503, 504].freeze

    while offset < file_size
      chunk_offset = offset
      chunk_length = [RESUMABLE_UPLOAD_CHUNK_BYTES, file_size - offset].min
      chunk_end = offset + chunk_length - 1
      request = Net::HTTP::Put.new(upload_url)
      request["Content-Type"] = mime_type
      request["Content-Length"] = chunk_length.to_s
      request["Content-Range"] = "bytes #{offset}-#{chunk_end}/#{file_size}"
      request.body_stream = File.open(file_path, "rb")
      request.body_stream.seek(offset)

      start_time = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      response = nil
      request_error = nil
      retry_chunk = false
      begin
        response = upload_http.request(request)
        code = response.code.to_i
        if [200, 201].include?(code)
          notify_upload_progress(on_progress, file_size, file_size, complete: true)
          return JSON.parse(response.body)
        elsif code == 308
          next_offset = offset_from_upload_response(response)
          raise "YouTube resumable upload made no progress" if next_offset <= offset

          offset = next_offset
          notify_upload_progress(on_progress, offset, file_size)
          chunk_attempts = 0
        elsif transient_http_codes.include?(code) && chunk_attempts < 2
          chunk_attempts += 1
          request_error = "HTTP #{code} (retrying chunk attempt #{chunk_attempts})"
          retry_chunk = true
        else
          raise "Failed to upload video chunk (#{response.code}): #{response.body}"
        end
      rescue *transient_errors => e
        raise if chunk_attempts >= 2

        chunk_attempts += 1
        request_error = "#{e.class}: #{e.message} (retrying chunk attempt #{chunk_attempts})"
        retry_chunk = true
      rescue StandardError => e
        request_error = e.message
        raise
      ensure
        request.body_stream.close if request.body_stream && !request.body_stream.closed?
        duration_ms = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - start_time) * 1000.0).round(1)
        parsed_body = JSON.parse(response.body) rescue nil if response&.body
        succeeded = [200, 201].include?(response&.code&.to_i)
        YoutubeRequestLoggerService.log_request(
          method: "PUT",
          url: upload_url.to_s,
          operation: "upload_video_chunk",
          status_code: response&.code&.to_i,
          duration_ms: duration_ms,
          quota_cost: 0,
          request_body_size: chunk_length,
          request_summary: {
            file_path: File.basename(file_path),
            file_size_mb: (file_size / (1024.0 * 1024.0)).round(2),
            offset_start: chunk_offset,
            offset_end: chunk_end
          },
          response_summary: parsed_body ? { video_id: parsed_body["id"] } : { next_offset: offset, error: response&.body&.slice(0, 200) },
          error: request_error
        )
      end

      if retry_chunk
        sleep(chunk_attempts)
        resumed = resumable_upload_offset(upload_http, upload_url, file_size)
        return JSON.parse(resumed.body) if resumed.is_a?(Net::HTTPResponse) && [200, 201].include?(resumed.code.to_i)
        offset = resumed if resumed.is_a?(Integer)
      end
    end

    raise "YouTube resumable upload ended without a completed response"
  end

  def upload_caption(video_id, vtt_content, language: "en", name: "English (Human Verified)", retry_auth: true)
    fetch_access_token! if @access_token.nil? && authenticated?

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
    http.open_timeout = API_OPEN_TIMEOUT_SECONDS
    http.read_timeout = API_READ_TIMEOUT_SECONDS
    http.write_timeout = API_WRITE_TIMEOUT_SECONDS

    caption_start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    res = nil
    caption_error = nil
    begin
      res = http.request(req)
      if [200, 201].include?(res.code.to_i)
        cost = PipelineConfigService.quota_costs["captions_upload"] || 400
        YoutubeQuotaService.record_spend!(cost, operation: "upload_caption")
        JSON.parse(res.body)
      elsif res.code.to_i == 401 && retry_auth && authenticated?
        fetch_access_token!
        upload_caption(video_id, vtt_content, language: language, name: name, retry_auth: false)
      else
        raise "YouTube Caption Upload failed (#{res.code}): #{res.body}"
      end
    rescue StandardError => e
      caption_error = e.message
      raise
    ensure
      caption_ms = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - caption_start) * 1000.0).round(1)
      cost = [200, 201].include?(res&.code&.to_i) ? (PipelineConfigService.quota_costs["captions_upload"] || 400) : 0
      YoutubeRequestLoggerService.log_request(
        method: "POST",
        url: uri.to_s,
        operation: "upload_caption",
        status_code: res&.code&.to_i,
        duration_ms: caption_ms,
        quota_cost: cost,
        request_body_size: body.bytesize,
        request_summary: { video_id: video_id, language: language, name: name },
        response_summary: res&.code.to_i < 300 ? { caption_uploaded: true } : { error: res&.body&.slice(0, 200) },
        error: caption_error
      )
    end
  end

  private

  def resumable_upload_offset(http, url, file_size)
    request = Net::HTTP::Put.new(url)
    request["Content-Length"] = "0"
    request["Content-Range"] = "bytes */#{file_size}"
    started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    response = http.request(request)
    duration_ms = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at) * 1000.0).round(1)

    YoutubeRequestLoggerService.log_request(
      method: "PUT",
      url: url.to_s,
      operation: "upload_video_status",
      status_code: response.code.to_i,
      duration_ms: duration_ms,
      quota_cost: 0,
      request_body_size: 0,
      request_summary: { file_size_bytes: file_size },
      response_summary: { range: response["Range"] },
      error: nil
    )

    return response if [200, 201].include?(response.code.to_i)
    return :expired if [404, 410].include?(response.code.to_i)
    return offset_from_upload_response(response) if response.code.to_i == 308

    raise "Failed to query YouTube resumable upload (#{response.code}): #{response.body}"
  end

  def offset_from_upload_response(response)
    range = response["Range"]
    return 0 if range.blank?

    match = range.match(/\Abytes=0-(\d+)\z/)
    raise "Invalid YouTube resumable upload range: #{range}" unless match

    match[1].to_i + 1
  end

  def notify_upload_progress(callback, bytes_confirmed, total_bytes, complete: false)
    return unless callback

    total = [total_bytes.to_i, 1].max
    confirmed = bytes_confirmed.to_i.clamp(0, total)
    callback.call({
      bytes_confirmed: confirmed,
      total_bytes: total_bytes.to_i,
      progress_percent: complete ? 100 : (100.0 * confirmed / total).floor,
      complete: complete
    })
  end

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

  def make_request(uri, method: :get, body: nil, retry_auth: true, operation: nil, quota_cost: nil, request_summary: nil)
    fetch_access_token! if @access_token.nil? && authenticated?

    http = Net::HTTP.new(uri.host, uri.port)
    http.use_ssl = true
    http.open_timeout = API_OPEN_TIMEOUT_SECONDS
    http.read_timeout = API_READ_TIMEOUT_SECONDS
    http.write_timeout = API_WRITE_TIMEOUT_SECONDS

    req = case method
    when :post then Net::HTTP::Post.new(uri)
    when :put then Net::HTTP::Put.new(uri)
    when :delete then Net::HTTP::Delete.new(uri)
    else Net::HTTP::Get.new(uri)
    end

    req["Authorization"] = "Bearer #{@access_token}" if @access_token
    req["Content-Type"] = "application/json"
    req.body = JSON.generate(body) if body

    start_time = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    res = nil
    req_error = nil
    inferred_op = operation || infer_operation(uri, method)
    inferred_cost = quota_cost || infer_quota_cost(inferred_op)

    begin
      res = http.request(req)
      if res.code.to_i == 403 && (res.body.include?("quota") || res.body.include?("exceeded"))
        YoutubeQuotaService.record_cooldown!("youtube_api_403_quota_exceeded")
        raise QuotaExceededError, "YouTube API quota exceeded (HTTP 403): #{res.body}"
      end
      if res.code.to_i == 401 && retry_auth && authenticated?
        fetch_access_token!
        return make_request(
          uri,
          method: method,
          body: body,
          retry_auth: false,
          operation: operation,
          quota_cost: quota_cost,
          request_summary: request_summary
        )
      end
      res
    rescue StandardError => e
      req_error = e.message
      raise
    ensure
      duration_ms = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - start_time) * 1000.0).round(1)
      parsed_resp = JSON.parse(res.body) rescue nil if res&.body
      resp_summary = if res&.is_a?(Net::HTTPSuccess)
                       if parsed_resp&.key?("items")
                         { items_count: parsed_resp["items"]&.size }
                       elsif parsed_resp&.key?("id")
                         { id: parsed_resp["id"] }
                       else
                         { success: true }
                       end
      else
                       { error: res&.body&.slice(0, 200) }
      end

      success = res&.is_a?(Net::HTTPSuccess) || res&.code.to_i == 204
      YoutubeRequestLoggerService.log_request(
        method: method.to_s.upcase,
        url: uri.to_s,
        operation: inferred_op,
        status_code: res&.code&.to_i,
        duration_ms: duration_ms,
        quota_cost: success ? inferred_cost : 0,
        request_body_size: body ? JSON.generate(body).bytesize : 0,
        request_summary: request_summary,
        response_summary: resp_summary,
        error: req_error
      )
    end
  end

  def infer_operation(uri, method)
    path = uri.path.to_s
    if path.include?("/channels")
      "get_channel_info"
    elsif path.include?("/videos")
      method == :put ? "update_video" : "get_video"
    elsif path.include?("/playlistItems")
      case method
      when :delete then "delete_playlist_item"
      when :post then "add_playlist_item"
      else "get_playlist_items"
      end
    elsif path.include?("/captions")
      "upload_caption"
    else
      "youtube_api_request"
    end
  end

  def infer_quota_cost(op)
    case op.to_s
    when "upload_video_chunk" then 0
    when "upload_caption" then PipelineConfigService.quota_costs["captions_upload"] || 400
    when "update_video" then PipelineConfigService.quota_costs["video_update"] || 50
    when "add_playlist_item" then PipelineConfigService.quota_costs["playlist_insert"] || 50
    when "delete_playlist_item" then 50
    when "playlist_contains_video" then PipelineConfigService.quota_costs["playlist_lookup"] || 1
    when "get_channel_info" then PipelineConfigService.quota_costs["channel_lookup"] || 1
    when "get_video" then PipelineConfigService.quota_costs["video_lookup"] || 1
    when "get_videos" then PipelineConfigService.quota_costs["video_batch_lookup"] || 1
    when "get_playlists" then PipelineConfigService.quota_costs["playlist_list"] || 1
    when "get_playlist_items" then PipelineConfigService.quota_costs["playlist_items_lookup"] || 1
    else 0
    end
  end

  def video_cache_key(video_id)
    "youtube:v1:video:#{video_id}"
  end

  def playlist_items_cache_key(playlist_id)
    "youtube:v1:playlist_items:#{playlist_id}"
  end

  def read_shared_cache(key)
    return nil unless defined?(Rails) && Rails.respond_to?(:cache) && Rails.cache

    Rails.cache.read(key)
  rescue StandardError
    nil
  end

  def write_shared_cache(key, value, expires_in:)
    return unless defined?(Rails) && Rails.respond_to?(:cache) && Rails.cache

    Rails.cache.write(key, value, expires_in: expires_in)
  rescue StandardError
    nil
  end

  def delete_shared_cache(key)
    return unless defined?(Rails) && Rails.respond_to?(:cache) && Rails.cache

    Rails.cache.delete(key)
  rescue StandardError
    nil
  end

  def cache_and_persist_video(video_id, payload)
    @video_cache[video_id] = payload
    write_shared_cache(video_cache_key(video_id), payload, expires_in: VIDEO_CACHE_TTL)
    YoutubeDatalakeSyncService.upsert_video_payload!(payload, record_snapshot: false)
  rescue StandardError
    nil
  end
end
