# frozen_string_literal: true

require "rails_helper"

RSpec.describe EpisodeMindmapExporter do
  let(:target) do
    MediaTarget.create!(
      slug: "mindmap-test-series",
      series_name: "Mindmap Test Series",
      playlist_id: "PLmindmapTest123",
      channel_handle: "@just3ws-mike",
      default_privacy: "public"
    )
  end

  let(:asset) do
    MediaAsset.create!(
      media_target: target,
      filename: "mindmap-ep.mp4",
      title: "Architecture & Oral History",
      status: "processed",
      video_id: "vid98765432",
      tags: ["SCMC", "Ruby", "Architecture"],
      lessons_learned: "- Preserve canonical transcripts\n- Keep hot lanes serial",
      transcript_vtt: <<~VTT
        WEBVTT

        00:00:02.000 --> 00:00:08.000
        Mike: Let us walk through the pipeline architecture.

        00:01:15.000 --> 00:01:22.000
        Guest: Separating enrichment from publishing makes quota holds painless.
      VTT
    )
  end

  describe ".export_markdown" do
    it "generates Markmap frontmatter, provenance, tags, takeaways, and timeline chapters" do
      Dir.mktmpdir do |dir|
        out = File.join(dir, "episode.mm.md")
        result = described_class.export_markdown(asset: asset, output_path: out)

        expect(result.format).to eq("md")
        expect(result.node_count).to be >= 8
        content = File.read(out)
        expect(content).to include("markmap:")
        expect(content).to include("# Architecture & Oral History")
        expect(content).to include("## Topics & Tags")
        expect(content).to include("- SCMC")
        expect(content).to include("## Transcript Chapters")
        expect(content).to include("00:00:02")
      end
    end
  end

  describe ".export_html" do
    it "renders interactive HTML via markmap-cli when installed" do
      skip "markmap-cli not installed" unless described_class.new.send(:resolve_markmap_bin)

      Dir.mktmpdir do |dir|
        out = File.join(dir, "episode.html")
        result = described_class.export_html(asset: asset, output_path: out)

        expect(result.format).to eq("html")
        expect(File.file?(out)).to be(true)
        expect(File.read(out)).to include("markmap")
      end
    end
  end
end
