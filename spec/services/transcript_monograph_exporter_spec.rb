# frozen_string_literal: true

require "rails_helper"

RSpec.describe TranscriptMonographExporter do
  let(:target) do
    MediaTarget.create!(
      slug: "sound-above-test",
      series_name: "The Sound Above",
      playlist_id: "PLsoundAboveTest123",
      channel_handle: "@just3ws-mike",
      default_privacy: "public"
    )
  end

  let(:canonical_asset) do
    MediaAsset.create!(
      media_target: target,
      filename: "ep-test.mp4",
      title: "Oral History Test Episode",
      description: "A canonical interview on software craftsmanship.",
      status: "processed",
      video_id: "abc123XYZ09",
      published_at: Time.utc(2026, 11, 20, 12, 0, 0),
      transcript_vtt: <<~VTT
        WEBVTT

        00:00:01.000 --> 00:00:05.000
        Mike: Welcome to The Sound Above.

        00:00:05.500 --> 00:00:10.000
        Guest: Great to be here talking about SCMC.
      VTT
    )
  end

  let(:quarantined_asset) do
    MediaAsset.create!(
      media_target: target,
      filename: "ai-draft.mp4",
      title: "Quarantined Draft",
      status: "enriched",
      transcript_text: "Synthetic draft text.",
      sidecar_data: { "episode_package" => { "id" => "draft-1" } }
    )
  end

  describe ".canonical_eligible?" do
    it "accepts processed canonical recordings with transcripts" do
      expect(described_class.canonical_eligible?(canonical_asset)).to be(true)
    end

    it "rejects unapproved AI episode_package drafts and blocked assets" do
      expect(described_class.canonical_eligible?(quarantined_asset)).to be(false)

      blocked = MediaAsset.create!(
        media_target: target,
        filename: "blocked.mp4",
        status: "blocked",
        transcript_text: "Held transcript."
      )
      expect(described_class.canonical_eligible?(blocked)).to be(false)
    end
  end

  describe ".export_markdown" do
    it "exports canonical turns and skips quarantined drafts" do
      Dir.mktmpdir do |dir|
        out = File.join(dir, "monograph.md")
        result = described_class.export_markdown(
          assets: [canonical_asset, quarantined_asset],
          title: "Test Monograph",
          output_path: out
        )

        expect(result.entry_count).to eq(1)
        expect(result.skipped_ids).to eq([quarantined_asset.id])
        content = File.read(out)
        expect(content).to include("**Mike:** Welcome to The Sound Above.")
        expect(content).to include("**Guest:** Great to be here talking about SCMC.")
        expect(content).not_to include("Quarantined Draft")
      end
    end
  end

  describe ".export_pdf" do
    it "compiles a PDF via Typst when typst is installed" do
      exporter = described_class.new
      skip "typst not installed" unless exporter.send(:resolve_bin, nil, "TYPST_BIN", "typst")

      Dir.mktmpdir do |dir|
        out = File.join(dir, "monograph.pdf")
        result = described_class.export_pdf(
          assets: [canonical_asset],
          title: "Test PDF Monograph",
          output_path: out
        )

        expect(result.format).to eq("pdf")
        expect(File.file?(out)).to be(true)
        expect(File.binread(out, 4)).to eq("%PDF")
      end
    end
  end

  describe ".export_epub" do
    it "compiles an EPUB3 via Pandoc when pandoc is installed" do
      exporter = described_class.new
      skip "pandoc not installed" unless exporter.send(:resolve_bin, nil, "PANDOC_BIN", "pandoc")

      Dir.mktmpdir do |dir|
        out = File.join(dir, "monograph.epub")
        result = described_class.export_epub(
          assets: [canonical_asset],
          title: "Test EPUB Monograph",
          output_path: out
        )

        expect(result.format).to eq("epub")
        expect(File.file?(out)).to be(true)
        expect(File.size(out)).to be > 500
      end
    end
  end
end
