# frozen_string_literal: true

require "rails_helper"

RSpec.describe "AhoyDashboard", type: :request do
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
