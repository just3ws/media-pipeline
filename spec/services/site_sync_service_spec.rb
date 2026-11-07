# frozen_string_literal: true

require "rails_helper"

RSpec.describe SiteSyncService do
  let(:tmp_dir) { Dir.mktmpdir }
  let(:video_assets_path) { File.join(tmp_dir, "_data", "video_assets.yml") }
  let(:transcripts_dir) { File.join(tmp_dir, "_data", "transcripts") }

  let(:target) do
    MediaTarget.create!(
      slug: "ramblin-amblin",
      series_name: "Ramblin' & Amblin'",
      playlist_id: "PLtest"
    )
  end

  let(:asset) do
    MediaAsset.create!(
      media_target: target,
      filename: "VID_20261022_105246955.mp4",
      title: "Ramblin' & Amblin' (2026-10-22): Test Spoken Hook",
      video_id: "test_vid_123",
      privacy: "public",
      status: "uploaded",
      recorded_at: Time.parse("2026-10-22 10:52:46 UTC"),
      transcript_text: "Hello world this is a test transcript",
      transcript_vtt: "WEBVTT\n\n00:00:00.000 --> 00:00:05.000\nHello world this is a test transcript\n"
    )
  end

  before do
    FileUtils.mkdir_p(File.dirname(video_assets_path))
    FileUtils.mkdir_p(transcripts_dir)
    File.write(video_assets_path, { "items" => [] }.to_yaml)

    stub_const("SiteSyncService::SITE_ROOT", tmp_dir)
  end

  after do
    FileUtils.rm_rf(tmp_dir)
  end

  it "syncs transcript file and updates video_assets.yml" do
    expect(described_class.sync_asset!(asset)).to be(true)

    slug = "ramblin-amblin-2026-10-22-test-spoken-hook"
    transcript_file = File.join(transcripts_dir, "#{slug}.yml")
    expect(File).to exist(transcript_file)

    transcript_data = YAML.safe_load_file(transcript_file)
    expect(transcript_data["speaker_map"]["M1"]["name"]).to eq("Mike Hall")
    expect(transcript_data["turns"]).not_to be_empty

    assets_data = YAML.safe_load_file(video_assets_path)
    entry = assets_data["items"].find { |a| a["id"] == slug }
    expect(entry).not_to be_nil
    expect(entry["title"]).to eq("Ramblin' & Amblin' (2026-10-22): Test Spoken Hook")
    youtube_platform = entry["platforms"].find { |p| p["platform"] == "youtube" }
    expect(youtube_platform["asset_id"]).to eq("test_vid_123")
    expect(entry["evergreen"]).to be_nil

    asset.update!(evergreen: true)
    described_class.sync_asset!(asset)
    updated_data = YAML.safe_load_file(video_assets_path)
    updated_entry = updated_data["items"].find { |a| a["id"] == slug }
    expect(updated_entry["evergreen"]).to be(true)
  end

  it "keeps the existing transcript identity when a published title changes" do
    stable_slug = "ramblin-amblin-2026-10-22-original-topic"
    File.write(video_assets_path, {
      "items" => [{
        "id" => stable_slug,
        "transcript_id" => stable_slug,
        "platforms" => [{ "platform" => "youtube", "asset_id" => asset.video_id }]
      }]
    }.to_yaml)
    asset.update!(title: "A Completely Different Curated Topic")

    expect(described_class.sync_asset!(asset)).to be(true)

    expect(File).to exist(File.join(transcripts_dir, "#{stable_slug}.yml"))
    expect(Dir.glob(File.join(transcripts_dir, "*.yml"))).to contain_exactly(
      File.join(transcripts_dir, "#{stable_slug}.yml")
    )
    entry = YAML.safe_load_file(video_assets_path).fetch("items").first
    expect(entry["id"]).to eq(stable_slug)
    expect(entry["transcript_id"]).to eq(stable_slug)
    expect(entry["title"]).to eq("A Completely Different Curated Topic")
  end

  it "retracts a private video's public entry and unreferenced transcript" do
    described_class.sync_asset!(asset)
    transcript_file = Dir.glob(File.join(transcripts_dir, "*.yml")).sole
    asset.update!(privacy: "private")

    expect(described_class.sync_asset!(asset)).to be(true)

    expect(YAML.safe_load_file(video_assets_path).fetch("items")).to be_empty
    expect(File).not_to exist(transcript_file)
  end

  it "fails when the site root is unavailable instead of reporting a silent sync" do
    stub_const("SiteSyncService::SITE_ROOT", File.join(tmp_dir, "missing-site"))

    expect { described_class.sync_asset!(asset) }
      .to raise_error(described_class::SyncError, /site root is unavailable/i)
  end

  it "fails before writing a transcript when the site manifest is missing" do
    FileUtils.rm_f(video_assets_path)

    expect { described_class.sync_asset!(asset) }
      .to raise_error(described_class::SyncError, /video_assets.yml.*missing/i)
    expect(Dir.glob(File.join(transcripts_dir, "*.yml"))).to be_empty
  end

  it "preserves an invalid site manifest and reports the sync failure" do
    File.write(video_assets_path, "items: [unterminated\n")

    expect { described_class.sync_asset!(asset) }
      .to raise_error(described_class::SyncError, /manifest.*invalid/i)
    expect(File.read(video_assets_path)).to eq("items: [unterminated\n")
    expect(Dir.glob(File.join(transcripts_dir, "*.yml"))).to be_empty
  end
end
