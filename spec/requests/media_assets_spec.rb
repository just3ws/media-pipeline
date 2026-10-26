# frozen_string_literal: true

require "rails_helper"

RSpec.describe "MediaAssets", type: :request do
  let(:target) do
    MediaTarget.create!(
      slug: "test-series",
      series_name: "Test Series",
      playlist_id: "PLTest123"
    )
  end

  let!(:asset) do
    MediaAsset.create!(
      media_target: target,
      filename: "test_recording.mp4",
      status: "processed",
      title: "Initial Title",
      description: "Initial description",
      video_id: "yt_123456",
      social_copy: "Check out this talk on YouTube!",
      lessons_learned: "Microphone gain was set too high."
    )
  end

  before do
    allow(SiteSyncService).to receive(:sync_asset!)
  end

  describe "GET /media_assets" do
    it "renders the assets index page successfully" do
      get media_assets_path
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Initial Title")
      expect(response.body).to include("test_recording.mp4")
    end

    it "exports assets in TSV format" do
      get media_assets_path(format: :tsv)
      expect(response).to have_http_status(:ok)
      expect(response.content_type).to include("text/tab-separated-values")
      expect(response.body).to include("ID\tSTATUS\tTARGET\tVIDEO_ID\tUPDATED_AT\tTITLE\tLESSONS_LEARNED\tSOCIAL_COPY")
      expect(response.body).to include("test-series\tyt_123456")
      expect(response.body).to include("Microphone gain was set too high.")
    end
  end

  describe "GET /media_assets/:id" do
    it "renders the show view with details" do
      get media_asset_path(asset)
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Initial Title")
      expect(response.body).to include("Microphone gain was set too high.")
      expect(response.body).to include("Check out this talk on YouTube!")
    end
  end

  describe "GET /media_assets/:id/edit" do
    it "renders the edit form with pipeline state banner and action choices" do
      get edit_media_asset_path(asset)
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Edit Media Record")
      expect(response.body).to include("Pipeline Status: processed")
      expect(response.body).to include("Save Local Record Only")
      expect(response.body).to include("Save &amp; Push to YouTube Now")
      expect(response.body).to include("Initial Title")
    end
  end

  describe "PATCH /media_assets/:id" do
    it "updates metadata locally without calling YouTube when save_local is chosen" do
      expect(YoutubeClient).not_to receive(:new)

      patch media_asset_path(asset), params: {
        commit_action: "save_local",
        media_asset: {
          title: "Updated Title Locally",
          social_copy: "New broadcast blurb",
          lessons_learned: "Fixed the mic level."
        }
      }

      expect(response).to redirect_to(media_asset_path(asset))
      follow_redirect!
      expect(response.body).to include("Updated Title Locally")
      expect(response.body).to include("YouTube video yt_123456 was not updated")

      asset.reload
      expect(asset.title).to eq("Updated Title Locally")
      expect(asset.social_copy).to eq("New broadcast blurb")
      expect(asset.lessons_learned).to eq("Fixed the mic level.")
    end

    it "pushes metadata updates to YouTube when save_and_push is chosen" do
      client_double = instance_double(YoutubeClient)
      allow(YoutubeClient).to receive(:new).and_return(client_double)
      expect(client_double).to receive(:update_video).with("yt_123456", any_args).and_return({ "id" => "yt_123456" })

      patch media_asset_path(asset), params: {
        commit_action: "save_and_push",
        media_asset: {
          title: "Pushed to YouTube Title",
          social_copy: "New broadcast blurb"
        }
      }

      expect(response).to redirect_to(media_asset_path(asset))
      follow_redirect!
      expect(response.body).to include("Pushed to YouTube Title")
      expect(response.body).to include("Propagated updates to YouTube")

      asset.reload
      expect(asset.title).to eq("Pushed to YouTube Title")
    end

    it "saves pre-flight metadata on an unprocessed asset without attempting YouTube sync" do
      pending_asset = MediaAsset.create!(
        media_target: target,
        filename: "VID_20261026_090000.mp4",
        status: "pending"
      )

      expect(YoutubeClient).not_to receive(:new)

      patch media_asset_path(pending_asset), params: {
        commit_action: "save_local",
        media_asset: {
          title: "Custom Pre-Flight Title",
          description: "Custom pre-flight description notes."
        }
      }

      expect(response).to redirect_to(media_asset_path(pending_asset))
      follow_redirect!
      expect(response.body).to include("Custom Pre-Flight Title")
      expect(response.body).to include("Saved pre-flight metadata")

      pending_asset.reload
      expect(pending_asset.title).to eq("Custom Pre-Flight Title")
      expect(pending_asset.description).to eq("Custom pre-flight description notes.")
    end
  end

  describe "POST /media_assets/:id/propagate" do
    it "calls YoutubeClient and redirects with success message" do
      client_double = instance_double(YoutubeClient)
      allow(YoutubeClient).to receive(:new).and_return(client_double)
      expect(client_double).to receive(:update_video).with("yt_123456", any_args).and_return({ "id" => "yt_123456" })

      post propagate_media_asset_path(asset)
      expect(response).to redirect_to(media_asset_path(asset))
      follow_redirect!
      expect(flash[:notice]).to include("Successfully propagated")
    end
  end
end
