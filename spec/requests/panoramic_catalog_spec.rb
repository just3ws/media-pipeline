# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Panoramic catalog endpoint", type: :request do
  it "returns the validated governance inventory as JSON" do
    get panoramic_catalog_path

    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq("application/json")
    expect(response.parsed_body.fetch("registry_id")).to eq("panoramic-view")
    expect(response.parsed_body.fetch("assets")).not_to be_empty
    expect(response.parsed_body.fetch("relations")).not_to be_empty
  end

  it "fails closed with a generic response when the catalog is invalid" do
    allow(PanoramicCatalogService).to receive(:load).and_raise(PanoramicCatalogService::InvalidCatalog, "private source detail")

    get panoramic_catalog_path

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to be_empty
  end
end
