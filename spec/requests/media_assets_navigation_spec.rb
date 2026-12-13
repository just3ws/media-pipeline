# frozen_string_literal: true

require "rails_helper"

RSpec.describe "MediaAssets prev/next and jump navigation", type: :request do
  let(:target) { MediaTarget.find_by(slug: "ramblin-amblin") || MediaTarget.create!(slug: "ramblin-amblin", series_name: "Ramblin' & Amblin'", playlist_id: "PLtest") }

  it "renders previous/next links and jump form on show" do
    first_asset = MediaAsset.create!(media_target: target, filename: "first.mp4", status: "blocked")
    middle_asset = MediaAsset.create!(media_target: target, filename: "middle.mp4", status: "blocked")
    last_asset = MediaAsset.create!(media_target: target, filename: "last.mp4", status: "blocked")

    get media_asset_path(middle_asset)
    expect(response).to have_http_status(:ok)
    expect(response.body).to include(media_asset_path(first_asset))
    expect(response.body).to include(media_asset_path(last_asset))
    expect(response.body).to include(jump_media_assets_path)
  end

  it "redirects jump to a valid asset ID and handles missing IDs" do
    asset = MediaAsset.create!(media_target: target, filename: "target.mp4", status: "blocked")

    get jump_media_assets_path(id: asset.id)
    expect(response).to redirect_to(media_asset_path(asset))

    get jump_media_assets_path(id: 999_999_999)
    expect(response).to redirect_to(media_assets_path)
    expect(flash[:alert]).to include("not found")
  end
end
