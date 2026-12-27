# frozen_string_literal: true

require "rails_helper"

RSpec.describe YoutubeClient do
  let(:mock_credentials) do
    {
      client_id: "test-client-id.apps.googleusercontent.com",
      client_secret: "test-client-secret",
      refresh_token: "test-refresh-token"
    }
  end

  describe "initialization & authentication" do
    it "initializes with provided credentials and is authenticated" do
      client = described_class.new(mock_credentials)

      expect(client).to be_authenticated
      expect(client.client_id).to eq("test-client-id.apps.googleusercontent.com")
      expect(client.client_secret).to eq("test-client-secret")
      expect(client.refresh_token).to eq("test-refresh-token")
    end

    it "is not authenticated when refresh_token is missing" do
      client = described_class.new(client_id: "id", client_secret: "secret", refresh_token: nil, load_from_disk: false)
      expect(client).not_to be_authenticated
    end

    it "raises error on fetch_access_token! if unauthenticated" do
      client = described_class.new(refresh_token: nil, load_from_disk: false)
      expect {
        client.fetch_access_token!
      }.to raise_error(/Missing YouTube OAuth refresh token/)
    end
  end

  describe "token exchange & API calls" do
    let(:client) { described_class.new(mock_credentials) }

    before do
      # Mock the Signet token fetch
      allow_any_instance_of(Signet::OAuth2::Client).to receive(:fetch_access_token!).and_return(
        "access_token" => "mock-access-token-123"
      )
      allow_any_instance_of(Signet::OAuth2::Client).to receive(:access_token).and_return("mock-access-token-123")
    end

    it "fetches access token successfully and logs the token refresh" do
      expect(YoutubeRequestLoggerService).to receive(:log_request).with(
        hash_including(operation: "refresh_token", method: "POST", status_code: 200)
      )

      token = client.fetch_access_token!
      expect(token).to eq("mock-access-token-123")
      expect(client.access_token).to eq("mock-access-token-123")
    end

    it "queries video details" do
      mock_response = instance_double(
        Net::HTTPSuccess,
        is_a?: true,
        code: "200",
        body: { items: [{ id: "vid123", snippet: { title: "Test Video" } }] }.to_json
      )
      allow(client).to receive(:make_request).and_return(mock_response)

      video = client.get_video("vid123")
      expect(video["id"]).to eq("vid123")
      expect(video["snippet"]["title"]).to eq("Test Video")
    end

    it "retrieves videos in batches of at most 50 IDs" do
      client.instance_variable_set(:@access_token, "cached-token")
      ids = 51.times.map { |index| format("%011d", index) }
      response = instance_double(Net::HTTPSuccess, is_a?: true, code: "200", body: { items: [] }.to_json)
      requested_batches = []
      allow(client).to receive(:make_request) do |uri, **_options|
        requested_batches << URI.decode_www_form(uri.query).to_h.fetch("id").split(",")
        response
      end

      expect(client.get_videos(ids)).to eq([])
      expect(requested_batches.map(&:size)).to eq([50, 1])
    end

    it "checks playlist membership with the filtered YouTube list endpoint" do
      client.instance_variable_set(:@access_token, "cached-token")
      response = instance_double(
        Net::HTTPSuccess,
        is_a?: true,
        code: "200",
        body: { items: [{ contentDetails: { videoId: "video-123" } }] }.to_json
      )
      expect(client).to receive(:make_request).with(
        satisfy do |uri|
          query = URI.decode_www_form(uri.query).to_h
          query.values_at("playlistId", "videoId", "maxResults") == ["playlist-123", "video-123", "1"]
        end,
        operation: "playlist_contains_video",
        quota_cost: 1,
        request_summary: { playlist_id: "playlist-123", video_id: "video-123" }
      ).and_return(response)
      expect(YoutubeQuotaService).to receive(:record_spend!).with(1, operation: "playlist_contains_video")

      expect(client.playlist_contains_video?("playlist-123", "video-123")).to be(true)
    end

    it "creates a public playlist and records its quota cost" do
      client.instance_variable_set(:@access_token, "cached-token")
      response = instance_double(Net::HTTPSuccess, is_a?: true, code: "200", body: { id: "PLnew" }.to_json)
      expect(client).to receive(:make_request).with(
        satisfy { |uri| URI.decode_www_form(uri.query).to_h["part"] == "snippet,status" },
        method: :post,
        body: { snippet: { title: "Tracer", description: "Synthetic" }, status: { privacyStatus: "public" } },
        operation: "create_playlist",
        quota_cost: 50,
        request_summary: { title: "Tracer", privacy_status: "public" }
      ).and_return(response)
      expect(YoutubeQuotaService).to receive(:record_spend!).with(50, operation: "create_playlist")

      expect(client.create_public_playlist(title: "Tracer", description: "Synthetic")["id"]).to eq("PLnew")
    end

    it "lists authenticated channel playlists and records read quota" do
      client.instance_variable_set(:@access_token, "cached-token")
      response = instance_double(Net::HTTPSuccess, is_a?: true, code: "200", body: { items: [{ id: "PLexisting" }] }.to_json)
      allow(client).to receive(:make_request).and_return(response)
      expect(YoutubeQuotaService).to receive(:record_spend!).with(1, operation: "get_playlists")

      expect(client.get_playlists.map { |item| item["id"] }).to eq(["PLexisting"])
    end

    it "logs outbound HTTP requests in make_request" do
      client.instance_variable_set(:@access_token, "cached-token")

      mock_http = instance_double(Net::HTTP)
      allow(Net::HTTP).to receive(:new).and_return(mock_http)
      allow(mock_http).to receive(:use_ssl=)
      allow(mock_http).to receive(:open_timeout=)
      allow(mock_http).to receive(:read_timeout=)
      allow(mock_http).to receive(:write_timeout=)

      mock_response = instance_double(
        Net::HTTPSuccess,
        is_a?: true,
        code: "200",
        body: { items: [{ id: "vid123" }] }.to_json
      )
      allow(mock_http).to receive(:request).and_return(mock_response)

      expect(YoutubeRequestLoggerService).to receive(:log_request).with(
        hash_including(
          method: "GET",
          operation: "get_video",
          status_code: 200,
          quota_cost: 1
        )
      )

      client.get_video("vid123")

      expect(mock_http).to have_received(:open_timeout=).with(10)
      expect(mock_http).to have_received(:read_timeout=).with(30)
      expect(mock_http).to have_received(:write_timeout=).with(30)
    end

    it "recovers the video ID from a completed resumable session without uploading again" do
      client.instance_variable_set(:@access_token, "cached-token")
      file = Tempfile.new(["resumable", ".mp4"])
      file.write("video bytes")
      file.flush

      response = Net::HTTPOK.new("1.1", "200", "OK")
      response.instance_variable_set(:@read, true)
      response.instance_variable_set(:@body, { id: "recovered_video_id" }.to_json)
      http = instance_double(Net::HTTP)
      allow(http).to receive(:use_ssl=)
      allow(http).to receive(:open_timeout=)
      allow(http).to receive(:write_timeout=)
      allow(http).to receive(:read_timeout=)
      allow(Net::HTTP).to receive(:new).and_return(http)
      allow(http).to receive(:request) do |request|
        expect(request["Content-Range"]).to eq("bytes */#{File.size(file.path)}")
        response
      end
      allow(YoutubeQuotaService).to receive(:record_spend!)
      allow(YoutubeQuotaService).to receive(:record_video_upload_call!)
      allow(YoutubeRequestLoggerService).to receive(:log_request)

      progress = []
      result = client.upload_video(
        file.path,
        { "snippet" => { "title" => "Test" }, "status" => {} },
        session_url: "https://www.googleapis.com/upload/youtube/v3/videos?upload_id=existing",
        on_progress: ->(value) { progress << value }
      )

      expect(result["id"]).to eq("recovered_video_id")
      expect(progress).to eq([{ bytes_confirmed: File.size(file.path), total_bytes: File.size(file.path), progress_percent: 100, complete: true }])
      expect(http).to have_received(:request).once
      expect(YoutubeQuotaService).not_to have_received(:record_spend!)
      expect(YoutubeQuotaService).not_to have_received(:record_video_upload_call!)
    ensure
      file&.close!
    end

    it "does not start a new upload when a resumable session has expired" do
      client.instance_variable_set(:@access_token, "cached-token")
      file = Tempfile.new(["expired-resumable", ".mp4"])
      file.write("video bytes")
      file.flush
      session_url = "https://www.googleapis.com/upload/youtube/v3/videos?upload_id=expired"
      http = instance_double(Net::HTTP)
      allow(http).to receive(:use_ssl=)
      allow(http).to receive(:open_timeout=)
      allow(http).to receive(:write_timeout=)
      allow(http).to receive(:read_timeout=)
      allow(Net::HTTP).to receive(:new).and_return(http)
      allow(client).to receive(:resumable_upload_offset).and_return(:expired)

      expect(http).not_to receive(:request)
      expect(client).to receive(:upload_video).once.with(
        file.path,
        { "snippet" => { "title" => "Test" }, "status" => {} },
        session_url: session_url
      ).and_call_original

      expect {
        client.upload_video(
          file.path,
          { "snippet" => { "title" => "Test" }, "status" => {} },
          session_url: session_url
        ) { |new_session_url| raise "unexpected session update: #{new_session_url.inspect}" }
      }.to raise_error(described_class::UploadSessionExpiredError, /outcome is ambiguous/i)
    ensure
      file&.close!
    end

    it "memoizes get_video per client instance and shares cache with get_videos" do
      client.instance_variable_set(:@access_token, "cached-token")
      batch_response = instance_double(
        Net::HTTPSuccess,
        is_a?: true,
        code: "200",
        body: { items: [{ id: "vid_cached", status: { privacyStatus: "public" } }] }.to_json
      )
      expect(client).to receive(:make_request).once.and_return(batch_response)

      videos = client.get_videos(["vid_cached"])
      expect(videos.first["id"]).to eq("vid_cached")
      expect(client.get_video("vid_cached")["id"]).to eq("vid_cached")
    end

    it "skips the 50-unit update_video write in set_video_privacy when privacy already matches" do
      client.instance_variable_set(:@access_token, "cached-token")
      allow(client).to receive(:get_video).with("vid_pub").and_return({
        "id" => "vid_pub",
        "status" => { "privacyStatus" => "public" }
      })
      expect(client).not_to receive(:update_video)

      result = client.set_video_privacy("vid_pub", "public")
      expect(result["id"]).to eq("vid_pub")
    end

    it "updates only status part in set_video_privacy when privacy differs" do
      client.instance_variable_set(:@access_token, "cached-token")
      allow(client).to receive(:get_video).with("vid_priv").and_return({
        "id" => "vid_priv",
        "status" => { "privacyStatus" => "public", "selfDeclaredMadeForKids" => false }
      })
      expect(client).to receive(:update_video).with(
        "vid_priv",
        { "status" => { "privacyStatus" => "private", "selfDeclaredMadeForKids" => false } }
      ).and_return({ "id" => "vid_priv", "status" => { "privacyStatus" => "private" } })

      client.set_video_privacy("vid_priv", "private")
    end

    it "clears a scheduled publish time when making a scheduled private video public" do
      client.instance_variable_set(:@access_token, "cached-token")
      allow(client).to receive(:get_video).with("vid_scheduled").and_return({
        "id" => "vid_scheduled",
        "status" => { "privacyStatus" => "private", "publishAt" => 2.hours.from_now.iso8601 }
      })
      expect(client).to receive(:update_video).with(
        "vid_scheduled", { "status" => { "privacyStatus" => "public" } }
      ).and_return({ "id" => "vid_scheduled", "status" => { "privacyStatus" => "public" } })

      client.set_video_privacy("vid_scheduled", "public")
    end

    it "retries transient Errno::ECONNRESET during upload_video chunk PUT" do
      client.instance_variable_set(:@access_token, "cached-token")
      tmp = Tempfile.new(["yt-chunk", ".mp4"])
      tmp.write("x" * 1024)
      tmp.close

      ok_resp = instance_double(Net::HTTPResponse, code: "200", body: { "id" => "yt_ok" }.to_json)
      upload_http = instance_double(Net::HTTP)
      allow(upload_http).to receive(:use_ssl=)
      allow(upload_http).to receive(:open_timeout=)
      allow(upload_http).to receive(:write_timeout=)
      allow(upload_http).to receive(:read_timeout=)
      calls = 0
      allow(upload_http).to receive(:request) do
        calls += 1
        raise Errno::ECONNRESET, "SSL_write" if calls == 1

        ok_resp
      end
      allow(Net::HTTP).to receive(:new).and_return(upload_http)
      allow(client).to receive(:resumable_upload_offset).and_return(0)
      allow(client).to receive(:sleep)

      result = client.upload_video(
        tmp.path,
        { snippet: { title: "Test", description: "Desc" } },
        session_url: "https://www.googleapis.com/upload/youtube/v3/videos?upload_id=abc"
      )
      expect(result["id"]).to eq("yt_ok")
      expect(calls).to eq(2)
    ensure
      tmp&.unlink
    end

    it "reports only server-confirmed resumable upload bytes" do
      client.instance_variable_set(:@access_token, "cached-token")
      tmp = Tempfile.new(["yt-progress", ".mp4"])
      tmp.write("x" * 1024)
      tmp.close

      accepted = instance_double(Net::HTTPResponse, code: "308", body: "")
      allow(accepted).to receive(:[]).with("Range").and_return("bytes=0-511")
      completed = instance_double(Net::HTTPResponse, code: "200", body: { "id" => "yt_progress" }.to_json)
      upload_http = instance_double(Net::HTTP)
      allow(upload_http).to receive(:use_ssl=)
      allow(upload_http).to receive(:open_timeout=)
      allow(upload_http).to receive(:write_timeout=)
      allow(upload_http).to receive(:read_timeout=)
      allow(upload_http).to receive(:request).and_return(accepted, completed)
      allow(Net::HTTP).to receive(:new).and_return(upload_http)
      allow(client).to receive(:resumable_upload_offset).and_return(0)
      progress = []

      result = client.upload_video(
        tmp.path,
        { snippet: { title: "Test", description: "Desc" } },
        session_url: "https://www.googleapis.com/upload/youtube/v3/videos?upload_id=abc",
        on_progress: ->(value) { progress << value }
      )

      expect(result["id"]).to eq("yt_progress")
      expect(progress).to include(hash_including(bytes_confirmed: 512, total_bytes: 1024, progress_percent: 50, complete: false))
      expect(progress.last).to include(bytes_confirmed: 1024, total_bytes: 1024, progress_percent: 100, complete: true)
    ensure
      tmp&.unlink
    end

    it "refreshes an expired access token once when caption upload returns 401" do
      client.instance_variable_set(:@access_token, "expired-token")
      unauthorized = instance_double(Net::HTTPResponse, code: "401", body: { error: { code: 401 } }.to_json)
      created = instance_double(Net::HTTPResponse, code: "201", body: { "id" => "cap_123" }.to_json)
      auth_headers = []

      http_double = instance_double(Net::HTTP)
      allow(http_double).to receive(:use_ssl=)
      allow(http_double).to receive(:open_timeout=)
      allow(http_double).to receive(:read_timeout=)
      allow(http_double).to receive(:write_timeout=)
      allow(http_double).to receive(:request) do |req|
        auth_headers << req["Authorization"]
        auth_headers.length == 1 ? unauthorized : created
      end
      allow(Net::HTTP).to receive(:new).and_return(http_double)

      result = client.upload_caption("vid_685", "WEBVTT\n\n00:00:00.000 --> 00:00:02.000\nHello\n")

      expect(result["id"]).to eq("cap_123")
      expect(auth_headers).to eq(["Bearer expired-token", "Bearer mock-access-token-123"])
    end
  end
end
