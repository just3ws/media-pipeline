# frozen_string_literal: true

require "rails_helper"

RSpec.describe YoutubePlaylistMembershipService do
  let(:client) { instance_double(YoutubeClient) }
  let(:quota) { class_double(YoutubeQuotaService, remaining_units: 10, next_reset_time: Time.zone.parse("2026-11-27 00:00")) }

  def service(**kwargs)
    described_class.new(client: client, quota: quota, **kwargs)
  end

  it "validates required playlists" do
    expect { service(action: "move", video_ids: [ "v1" ], to: "PLb") }.to raise_error(ArgumentError, /--from/)
    expect { service(action: "add", video_ids: [ "v1" ]) }.to raise_error(ArgumentError, /--to/)
    expect { service(action: "move", video_ids: [ "v1" ], from: "PLa", to: "PLa") }.to raise_error(ArgumentError, /differ/)
    expect { service(action: "add", video_ids: [], to: "PLa") }.to raise_error(ArgumentError, /video ID/)
  end

  it "makes no API calls in dry run" do
    result = service(action: "move", video_ids: %w[v1 v2 v1], from: "PLa", to: "PLb").call
    expect(result.remaining).to eq(%w[v1 v2])
    expect(result.done).to be_empty
  end

  it "moves, skipping already-correct memberships" do
    allow(quota).to receive(:can_afford?).and_return(true)
    allow(client).to receive(:playlist_contains_video?).with("PLb", "v1").and_return(false)
    allow(client).to receive(:playlist_contains_video?).with("PLb", "v2").and_return(true)
    allow(client).to receive(:find_playlist_item_id).with("PLa", "v1").and_return("item1")
    allow(client).to receive(:find_playlist_item_id).with("PLa", "v2").and_return(nil)
    expect(client).to receive(:add_playlist_item).with("PLb", "v1").once
    expect(client).to receive(:delete_playlist_item).with("item1").once

    result = service(action: "move", video_ids: %w[v1 v2], from: "PLa", to: "PLb", apply: true).call
    expect(result.done).to eq(%w[v1])
    expect(result.skipped).to eq(%w[v2])
    expect(result.stopped_reason).to be_nil
  end

  it "stops cleanly when quota cannot cover the next video" do
    allow(quota).to receive(:can_afford?).with(described_class.video_cost("remove")).and_return(true, false)
    allow(client).to receive(:find_playlist_item_id).and_return("item1")
    allow(client).to receive(:delete_playlist_item).and_return(true)

    result = service(action: "remove", video_ids: %w[v1 v2 v3], from: "PLa", apply: true).call
    expect(result.done).to eq(%w[v1])
    expect(result.remaining).to eq(%w[v2 v3])
    expect(result.failed).to be_empty
    expect(result.stopped_reason).to start_with("quota:")
  end

  it "stops and reports remaining IDs on an API error" do
    allow(quota).to receive(:can_afford?).and_return(true)
    allow(client).to receive(:playlist_contains_video?).and_raise("boom")

    result = service(action: "add", video_ids: %w[v1 v2], to: "PLb", apply: true).call
    expect(result.failed).to eq([ { "video_id" => "v1", "error" => "boom" } ])
    expect(result.remaining).to eq(%w[v2])
  end

  it "prices a move as add plus remove" do
    expect(described_class.video_cost("move")).to eq(described_class.video_cost("add") + described_class.video_cost("remove"))
  end
end
