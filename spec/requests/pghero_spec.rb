# frozen_string_literal: true

require "rails_helper"

RSpec.describe "PgHero", type: :request do
  it "renders its development dashboard in the test environment" do
    get "/pghero"
    follow_redirect! if response.redirect?

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("PgHero")
  end
end
