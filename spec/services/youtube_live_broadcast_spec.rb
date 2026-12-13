# frozen_string_literal: true

require "rails_helper"

RSpec.describe YoutubeClient, "live broadcasts" do
  let(:client) do
    described_class.new(
      client_id: "test-client-id.apps.googleusercontent.com",
      client_secret: "test-client-secret",
      refresh_token: "test-refresh-token"
    )
  end

  def ok_response(payload)
    res = Net::HTTPOK.new("1.1", "200", "OK")
    allow(res).to receive(:body).and_return(payload.to_json)
    res
  end

  before do
    allow(client).to receive(:fetch_access_token!).and_return("test-access-token")
    client.instance_variable_set(:@access_token, "test-access-token")
    allow(YoutubeQuotaService).to receive(:record_spend!)
  end

  it "lists live streams via YouTube Data API v3" do
    expect(client).to receive(:make_request)
      .with(
        satisfy { |uri| uri.to_s.include?("liveStreams?part=snippet,cdn,status&mine=true") },
        operation: "list_live_streams",
        quota_cost: 1,
        request_summary: { mine: true }
      )
      .and_return(ok_response(items: [{ "id" => "stream-123", "snippet" => { "title" => "Default stream key" } }]))

    streams = client.list_live_streams
    expect(streams.size).to eq(1)
    expect(streams.first["id"]).to eq("stream-123")
  end

  it "lists live broadcasts filtered by status" do
    expect(client).to receive(:make_request)
      .with(
        satisfy { |uri| uri.to_s.include?("liveBroadcasts?part=snippet%2Cstatus%2CcontentDetails&broadcastStatus=upcoming") },
        operation: "list_live_broadcasts",
        quota_cost: 1,
        request_summary: { status: "upcoming" }
      )
      .and_return(ok_response(items: [{ "id" => "bc-1", "snippet" => { "title" => "Upcoming Stream" } }]))

    broadcasts = client.list_live_broadcasts(status: "upcoming")
    expect(broadcasts.size).to eq(1)
    expect(broadcasts.first["id"]).to eq("bc-1")
  end

  it "creates and binds a live broadcast" do
    expect(client).to receive(:make_request)
      .with(
        satisfy { |uri| uri.to_s.include?("liveBroadcasts?part=snippet,status,contentDetails") },
        method: :post,
        body: hash_including(
          "snippet" => hash_including("title" => "Studio Workbench"),
          "status" => hash_including("privacyStatus" => "unlisted")
        ),
        operation: "create_live_broadcast",
        quota_cost: 50,
        request_summary: { title: "Studio Workbench", privacy_status: "unlisted" }
      )
      .and_return(ok_response("id" => "bc-new", "snippet" => { "title" => "Studio Workbench" }))

    expect(client).to receive(:make_request)
      .with(
        satisfy { |uri| uri.to_s.include?("liveBroadcasts/bind?id=bc-new&part=id%2Csnippet%2CcontentDetails%2Cstatus&streamId=stream-123") },
        method: :post,
        operation: "bind_live_broadcast",
        quota_cost: 50,
        request_summary: { broadcast_id: "bc-new", stream_id: "stream-123" }
      )
      .and_return(ok_response(
                    "id" => "bc-new",
                    "snippet" => { "title" => "Studio Workbench" },
                    "status" => { "privacyStatus" => "unlisted" },
                    "contentDetails" => { "boundStreamId" => "stream-123" }
                  ))

    created = client.create_live_broadcast(
      title: "Studio Workbench",
      description: "Live walkthrough",
      scheduled_start_time: "2026-12-13T02:00:00Z",
      privacy_status: "unlisted"
    )
    expect(created["id"]).to eq("bc-new")

    bound = client.bind_live_broadcast(broadcast_id: created["id"], stream_id: "stream-123")
    expect(bound.dig("contentDetails", "boundStreamId")).to eq("stream-123")
  end
end
