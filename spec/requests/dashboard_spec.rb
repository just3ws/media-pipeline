# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Dashboard", type: :request do
  describe "GET /" do
    let!(:target) do
      MediaTarget.create!(
        slug: "the-sound-above",
        series_name: "The Sound Above",
        playlist_id: "PLVcmLmfz2uyA"
      )
    end

    let!(:asset) do
      MediaAsset.create!(
        media_target: target,
        filename: "episode-00.mp4",
        status: "processed",
        title: "Episode 00: Provenance"
      )
    end

    it "renders the operations dashboard successfully" do
      get "/"
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Media Pipeline Cockpit")
      expect(response.body).to include("The Sound Above")
      expect(response.body).to include("Episode 00: Provenance")
    end
  end
end
