# frozen_string_literal: true

require "rails_helper"

RSpec.describe PipelineLineageGraphService do
  let(:target) do
    MediaTarget.create!(
      slug: "lineage-test-series",
      series_name: "Lineage Test Series",
      playlist_id: "PLlineageTest123",
      channel_handle: "@just3ws-mike",
      default_privacy: "private"
    )
  end

  let(:asset) do
    MediaAsset.create!(
      media_target: target,
      filename: "interview-test.mp4",
      title: "Lineage Smoke Interview",
      status: "processed",
      video_id: "dQw4w9WgXcQ",
      privacy: "public",
      sidecar_data: {
        "content_sha256" => "abcdef1234567890abcdef",
        "auto_grade" => {
          "overall" => { "score" => "good" },
          "audio" => { "integrated_lufs" => -14.2 }
        }
      }
    )
  end

  describe ".for_asset" do
    it "emits valid Graphviz DOT provenance including identity, AV grade, YouTube, and events" do
      asset.media_asset_events.create!(event_type: "enriched")
      dot = described_class.for_asset(asset)

      expect(dot).to include("digraph asset_lineage_#{asset.id}")
      expect(dot).to include("lineage-test-series")
      expect(dot).to include("sha256:abcdef123456")
      expect(dot).to include("AV grade: good (-14.2 LUFS)")
      expect(dot).to include("dQw4w9WgXcQ")
      expect(dot).to include("Recent Lifecycle Events")
    end
  end

  describe ".for_batch" do
    it "emits a batch state snapshot graph filtered by target" do
      asset
      dot = described_class.for_batch(target_slug: target.slug, limit: 10)

      expect(dot).to include("digraph pipeline_batch_state")
      expect(dot).to include("target: lineage-test-series")
      expect(dot).to include("state_processed")
      expect(dot).to include("##{asset.id}: Lineage Smoke Interview")
    end
  end

  describe ".render_svg" do
    it "renders an SVG when Graphviz dot is available" do
      skip "Graphviz dot not installed" unless described_class.resolve_dot_bin

      dot = described_class.for_asset(asset)
      svg = described_class.render_svg(dot)
      expect(svg).to include("<svg")
    end
  end
end
