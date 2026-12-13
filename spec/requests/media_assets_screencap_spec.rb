# frozen_string_literal: true

require "rails_helper"
require "tmpdir"

RSpec.describe "MediaAssets screencap endpoint", type: :request do
  let(:target) { MediaTarget.find_by(slug: "ramblin-amblin") || MediaTarget.create!(slug: "ramblin-amblin", series_name: "Ramblin' & Amblin'", playlist_id: "PLtest") }

  it "returns bad_request for an out-of-range slot" do
    asset = MediaAsset.create!(media_target: target, filename: "test.mp4", status: "blocked")
    get screencap_media_asset_path(asset, slot: 9)
    expect(response).to have_http_status(:bad_request)
  end

  it "returns not_found when no source file or cached frame exists" do
    asset = MediaAsset.create!(media_target: target, filename: "missing.mp4", status: "blocked")
    get screencap_media_asset_path(asset, slot: 1)
    expect(response).to have_http_status(:not_found)
  end

  it "serves cached JPEG screencap inline" do
    asset = MediaAsset.create!(media_target: target, filename: "cached.mp4", status: "blocked", duration_seconds: 12.0)
    cache_dir = Rails.root.join("tmp", "thumbnails")
    FileUtils.mkdir_p(cache_dir)
    frame_path = cache_dir.join("screencap_#{asset.id}_slot_2.jpg")
    File.binwrite(frame_path, "\xFF\xD8\xFF\xE0TESTJPEG")

    get screencap_media_asset_path(asset, slot: 2)
    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq("image/jpeg")
  ensure
    FileUtils.rm_f(frame_path) if frame_path
  end

  it "clears cached screencap frames on refresh_screencaps" do
    asset = MediaAsset.create!(media_target: target, filename: "refresh.mp4", status: "blocked", duration_seconds: 12.0)
    cache_dir = Rails.root.join("tmp", "thumbnails")
    FileUtils.mkdir_p(cache_dir)
    frame_path = cache_dir.join("screencap_#{asset.id}_slot_1.jpg")
    File.binwrite(frame_path, "\xFF\xD8\xFF\xE0OLD")

    post refresh_screencaps_media_asset_path(asset)
    expect(response).to have_http_status(:redirect)
    expect(File.exist?(frame_path)).to be(false)
  end
end
