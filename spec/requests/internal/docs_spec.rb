# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Internal::Docs", type: :request do
  describe "GET /_docs" do
    it "renders the internal documentation dashboard and panoramic tabs" do
      get "/_docs"
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Media Pipeline Architecture")
      expect(response.body).to include("01-toolchain-and-ingress")
      expect(response.body).to include("c4-context-container")

      %w[journeys panoramic otel proofs telemetry cascades security ponytail graphql nist].each do |tab|
        get "/_docs", params: { tab: tab }
        expect(response).to have_http_status(:ok)
      end
    end
  end

  describe "GET /_docs/chapters/:name" do
    it "renders an audit chapter" do
      get "/_docs/chapters/01-toolchain-and-ingress"
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Environment, Toolchain, and Ingress Audit")
    end

    it "returns 404 for unknown chapters" do
      get "/_docs/chapters/nonexistent-chapter"
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "GET /_docs/diagrams/:name" do
    it "renders the interactive diagram viewer and serves raw SVG" do
      get "/_docs/diagrams/c4-context-container"
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Toggle Source")

      get "/_docs/diagrams/c4-context-container/svg"
      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("image/svg+xml")
    end
  end

  describe "GET /_docs/man/:page" do
    it "renders a man page via mandoc -Thtml" do
      get "/_docs/man/mp-audit"
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("MP-AUDIT")
    end
  end
end
