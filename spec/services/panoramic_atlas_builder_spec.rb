# frozen_string_literal: true

require "rails_helper"

RSpec.describe PanoramicAtlasBuilder do
  describe ".render_html" do
    it "renders a self-contained interactive HTML atlas with flows, inspector, and Z3 proof witnesses" do
      html = described_class.render_html

      expect(html).to include("<!DOCTYPE html>")
      expect(html).to include("Panoramic View Interactive Atlas")
      expect(html).to include("media-publication.v3")
      expect(html).to include("ztranscribe.v1")
      expect(html).to include("PROVED: unsat (Z3)")
      expect(html).to include("Theorem 1")
      expect(html).to include("Theorem 5")
      expect(html).to include("quota_gate")
      expect(html).to include("(check-sat)")
    end
  end

  describe ".build!" do
    it "writes the atlas HTML file to disk" do
      Dir.mktmpdir do |dir|
        out = File.join(dir, "index.html")
        written = described_class.build!(output_path: out)

        expect(written).to eq(out)
        expect(File.file?(out)).to be(true)
        expect(File.size(out)).to be > 10_000
      end
    end
  end
end
