# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Panoramic Nested & Live SVG Diagrams", type: :request do
  it "renders nested D2 with embedded ztranscribe.v1 subprocess and live checkpoint metrics" do
    definition = PanoramicFlowRegistry.fetch("media-publication.v3")
    stats = { "transcription.local.ztranscribe" => { count: 12, median_ms: 850, errors: 1 } }
    d2 = PanoramicD2Renderer.render(definition, stats: stats, nested: true)

    expect(d2).to include("sub_start_fast_wav")
    expect(d2).to include("sub_transcription_confidence_gate")
    expect(d2).to include("n=12 | p50=850ms | err=1")
  end

  it "serves live SVG diagrams for ztranscribe.v1 and nested media-publication.v3" do
    allow(PanoramicD2Renderer).to receive(:render_live_svg).and_return("<svg xmlns='http://www.w3.org/2000/svg'></svg>")
    headers = { "HTTP_USER_AGENT" => "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36" }

    get "/panoramic/ztranscribe/diagram.svg", headers: headers
    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq("image/svg+xml")

    get "/panoramic/diagram.svg", params: { flow_id: "media-publication.v3", nested: "1" }, headers: headers
    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq("image/svg+xml")
  end
end
