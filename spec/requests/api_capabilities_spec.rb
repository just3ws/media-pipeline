# frozen_string_literal: true

require "rails_helper"

RSpec.describe "API Capabilities Discovery", type: :request do
  describe "GET /api/capabilities" do
    it "returns the canonical capabilities and discovery manifest" do
      get "/api/capabilities"

      expect(response).to have_http_status(:ok)
      body = JSON.parse(response.body)
      expect(body["schema_version"]).to eq("1.0.0")
      expect(body["service"]).to eq("media-pipeline")
      expect(body.dig("discovery", "cli", "capabilities")).to eq("bin/mp-capabilities")
      expect(body.dig("discovery", "mcp", "args")).to eq(["bin/mcp_server.rb"])
      expect(body["mcp_tools"]).to be_an(Array)
      expect(body["mcp_resources"]).to be_an(Array)
      expect(body["mcp_prompts"]).to be_an(Array)
    end
  end

  describe "GET /.well-known/media-pipeline-capabilities.json" do
    it "serves the same canonical manifest at the well-known discovery path" do
      get "/.well-known/media-pipeline-capabilities.json"

      expect(response).to have_http_status(:ok)
      body = JSON.parse(response.body)
      expect(body["service"]).to eq("media-pipeline")
      expect(body.dig("discovery", "http", "well_known")).to include("/.well-known/media-pipeline-capabilities.json")
    end
  end
end
