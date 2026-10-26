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
        sync_state: "in_sync",
        title: "Episode 00: Provenance",
        description: "Foundational provenance review.",
        transcript_text: "[SCENE] Studio Introduction: The Sound Above."
      )
    end

    it "renders the operations dashboard successfully with all 9 operational tabs" do
      get "/"
      expect(response).to have_http_status(:ok)

      # Header and KPI
      expect(response.body).to include("YouTube Operations &amp; Media Pipeline Cockpit")
      expect(response.body).to include("Strict 1-Item WIP Limit")
      expect(response.body).to include("The Sound Above")

      # All 9 tab panes
      expect(response.body).to include('id="tab-pane-queue"')
      expect(response.body).to include('id="tab-pane-teleprompter"')
      expect(response.body).to include('id="tab-pane-status"')
      expect(response.body).to include('id="tab-pane-audit"')
      expect(response.body).to include('id="tab-pane-live"')
      expect(response.body).to include('id="tab-pane-workshop"')
      expect(response.body).to include('id="tab-pane-analytics"')
      expect(response.body).to include('id="tab-pane-bpmn"')
      expect(response.body).to include('id="tab-pane-architecture"')

      # Key Subsystem Integrations
      expect(response.body).to include('id="bpmn-svg-canvas"')
      expect(response.body).to include('id="teleprompter-viewport"')
      expect(response.body).to include('id="teleprompter-draft-indicator"')
      expect(response.body).to include('id="teleprompter-edit-all-btn"')
      expect(response.body).to include("Copy Rundown")
      expect(response.body).to include("textream://read?text=")
      expect(response.body).to include("Catalog Quality Health Score")
      expect(response.body).to include("Corpus Intelligence Transcript Search")
      expect(response.body).to include("Active Queue Swimlanes")
      expect(response.body).to include("Configuration-Driven Pipeline Steps")

      # Zero em dash compliance check on rendered response body
      dash_char = "\u2014"
      expect(response.body).not_to include(dash_char)
    end
  end
end
