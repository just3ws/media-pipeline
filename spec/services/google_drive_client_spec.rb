# frozen_string_literal: true

require "rails_helper"

RSpec.describe GoogleDriveClient do
  let(:mock_credentials) do
    {
      client_id: "drive-test-client-id.apps.googleusercontent.com",
      client_secret: "drive-test-client-secret",
      refresh_token: "drive-test-refresh-token"
    }
  end

  describe "initialization and authentication" do
    it "initializes with credentials and reports authenticated" do
      client = described_class.new(mock_credentials)

      expect(client).to be_authenticated
      expect(client.client_id).to eq("drive-test-client-id.apps.googleusercontent.com")
      expect(client.client_secret).to eq("drive-test-client-secret")
      expect(client.refresh_token).to eq("drive-test-refresh-token")
    end

    it "reports unauthenticated when refresh token is nil" do
      client = described_class.new(client_id: "id", client_secret: "secret", refresh_token: nil, credentials_path: "/nonexistent")
      expect(client).not_to be_authenticated
    end

    it "raises error on fetch_access_token! when unauthenticated" do
      client = described_class.new(client_id: "id", client_secret: "secret", refresh_token: nil, credentials_path: "/nonexistent")
      expect {
        client.fetch_access_token!
      }.to raise_error(/Missing Google Drive OAuth refresh token/)
    end
  end

  describe "token exchange and API queries" do
    let(:client) { described_class.new(mock_credentials) }

    before do
      allow_any_instance_of(Signet::OAuth2::Client).to receive(:fetch_access_token!).and_return(
        "access_token" => "mock-drive-access-token"
      )
      allow_any_instance_of(Signet::OAuth2::Client).to receive(:access_token).and_return("mock-drive-access-token")
    end

    it "exchanges refresh token for access token" do
      token = client.fetch_access_token!
      expect(token).to eq("mock-drive-access-token")
      expect(client.access_token).to eq("mock-drive-access-token")
    end

    it "queries files via Google Drive REST API" do
      mock_response = instance_double(
        Net::HTTPSuccess,
        is_a?: true,
        code: "200",
        body: {
          "files" => [
            {
              "id" => "drive_file_123",
              "name" => "errata-recording.mp4",
              "mimeType" => "video/mp4",
              "size" => 10485760
            }
          ]
        }.to_json
      )
      allow(client).to receive(:make_request).and_return(mock_response)

      files = client.list_files(folder_id: "folder_abc")
      expect(files.size).to eq(1)
      expect(files.first["id"]).to eq("drive_file_123")
      expect(files.first["name"]).to eq("errata-recording.mp4")
    end

    it "gets file metadata" do
      mock_response = instance_double(
        Net::HTTPSuccess,
        is_a?: true,
        code: "200",
        body: {
          "id" => "drive_file_123",
          "name" => "errata-recording.mp4",
          "size" => 10485760
        }.to_json
      )
      allow(client).to receive(:make_request).and_return(mock_response)

      meta = client.get_file_metadata("drive_file_123")
      expect(meta["id"]).to eq("drive_file_123")
      expect(meta["name"]).to eq("errata-recording.mp4")
    end
  end

  describe "local fallback" do
    it "falls back to local cloud storage directory when unauthenticated" do
      client = described_class.new(client_id: "id", client_secret: "sec", refresh_token: nil, credentials_path: "/nonexistent")
      allow(client).to receive(:local_cloud_storage_root).and_return(nil)

      files = client.list_files
      expect(files).to eq([])
    end
  end
end
