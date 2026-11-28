# frozen_string_literal: true

require "rails_helper"

RSpec.describe PanoramicD2Renderer do
  describe ".render" do
    it "renders deterministic D2 topology from media-publication.v3 flow" do
      definition = PanoramicFlowRegistry.fetch("media-publication.v3")
      d2 = described_class.render(definition)

      expect(d2).to include("direction: right")
      expect(d2).to include('intake: "Intake"')
      expect(d2).to include('publication: "Publication"')
      expect(d2).to include('lifecycle: "Lifecycle"')
      expect(d2).to include("style.double-border: true")
      expect(d2).to include("hydration.content_identity -> hydration.duplicate")
      expect(d2).to include('style.stroke: "#dc2626"')
    end

    it "renders deterministic D2 topology from ztranscribe.v1 flow" do
      definition = PanoramicFlowRegistry.fetch("ztranscribe.v1")
      d2 = described_class.render(definition)

      expect(d2).to include('ingress: "1. Audio Ingress & Routing"')
      expect(d2).to include('inference: "2. Apple Metal GPU Whisper STT"')
      expect(d2).to include("ingress.start_fast_wav -> ingress.input_routing_gate")
    end
  end

  describe ".check_freshness" do
    it "reports zero drift for generated docs/diagrams/*.d2 files" do
      expect(described_class.check_freshness).to eq([])
    end

    it "detects missing or stale files in a custom directory" do
      Dir.mktmpdir do |dir|
        drifted = described_class.check_freshness(output_dir: dir)
        expect(drifted.size).to eq(described_class::DEFAULT_FLOW_IDS.size)
      end
    end
  end
end
