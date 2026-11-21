# frozen_string_literal: true

require "rails_helper"

RSpec.describe "AhoyDashboard", type: :request do
  describe "anonymous cockpit tracking" do
    it "persists a visit and a low-cardinality event without a query string" do
      get "/?asset_id=123&title=private", headers: { "User-Agent" => "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 Chrome/123.0.0.0 Safari/537.36" }

      visit = Ahoy::Visit.order(:id).last
      event = Ahoy::Event.order(:id).last

      expect(response).to have_http_status(:ok)
      expect(visit).to be_present
      expect(visit.landing_page).to eq("/")
      expect(event.name).to eq("cockpit.page_view")
      expect(event.properties).to include("surface" => "dashboard")
      expect(event.properties.except("trace_id", "span_id").to_s).not_to include("123", "private")
    end

    it "accepts allowlisted browser events and stores no extra event properties" do
      post "/ahoy/events",
        params: {
          visit_token: SecureRandom.uuid,
          visitor_token: SecureRandom.uuid,
          events: [
            {
              name: "cockpit.tab_selected",
              properties: { tab: "analytics", asset_id: "123", transcript: "private" },
              time: Time.current.to_f
            },
            {
              name: "asset.title",
              properties: { title: "private" },
              time: Time.current.to_f
            }
          ]
        }.to_json,
        headers: {
          "Content-Type" => "application/json",
          "User-Agent" => "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 Chrome/123.0.0.0 Safari/537.36"
        }

      expect(response).to have_http_status(:ok)
      properties = Ahoy::Event.order(:id).last.properties
      expect(properties).to include("tab" => "analytics")
      expect(properties.keys - %w[tab trace_id span_id]).to be_empty
      expect(Ahoy::Event.where(name: "asset.title")).to be_empty
    end

    it "serves Ahoy.js through the pinned Importmap asset" do
      get "/"
      ahoy_asset = response.body.match(/\"ahoy\":\s*\"([^\"]+)\"/)

      expect(response).to have_http_status(:ok)
      expect(ahoy_asset).to be_present

      get URI(ahoy_asset[1]).path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Ahoy.js")
    end

    it "excludes health checks from analytics" do
      visit_count = Ahoy::Visit.count
      event_count = Ahoy::Event.count

      get "/up"

      expect(response).to have_http_status(:ok)
      expect(Ahoy::Visit.count).to eq(visit_count)
      expect(Ahoy::Event.count).to eq(event_count)
    end
  end

  describe "GET /ahoy" do
    it "renders the sovereign analytics dashboard successfully" do
      get "/ahoy"
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Ahoy Sovereign Analytics")
      expect(response.body).to include("Total Visits")
      expect(response.body).to include("Unique Visitors")
    end
  end

  describe "GET /analytics" do
    it "redirects to /ahoy" do
      get "/analytics"
      expect(response).to redirect_to("/ahoy")
    end
  end
end
