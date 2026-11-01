# frozen_string_literal: true

require "rails_helper"

RSpec.describe PanoramicFlowDefinition do
  it "defines the ideal flow stages and tracker checkpoints from one versioned contract" do
    definition = described_class.load

    expect(definition.flow_id).to eq("media-publication.v1")
    expect(definition.stages.map(&:first)).to include("local_transcription", "canonical_transcription")
    expect(definition.expected_checkpoints).to include(
      "transcription.audio.extract",
      "transcription.local.ztranscribe",
      "transcription.canonical_enqueue"
    )
  end

  it "rejects flow edges that reference unknown nodes" do
    definition = described_class.allocate
    allow(definition).to receive(:data).and_return({ "nodes" => [{ "id" => "start" }], "flows" => [{ "from" => "start", "to" => "missing" }] })
    allow(definition).to receive(:nodes).and_return([{ "id" => "start" }])
    allow(definition).to receive(:flows).and_return([{ "from" => "start", "to" => "missing" }])

    expect { definition.send(:validate!) }.to raise_error(ArgumentError, "Panoramic flow references an unknown node")
  end
end
