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

    it "logs outbound HTTP requests in make_request" do
      client.instance_variable_set(:@access_token, "cached-token")

      mock_http = instance_double(Net::HTTP)
      allow(Net::HTTP).to receive(:new).and_return(mock_http)
      allow(mock_http).to receive(:use_ssl=)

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
    end
  end
end
