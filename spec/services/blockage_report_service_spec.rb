# frozen_string_literal: true

require "rails_helper"

RSpec.describe BlockageReportService do
  let(:target) { MediaTarget.create!(slug: "report-test", series_name: "Report Test", playlist_id: "PLTest123") }

  it "classifies quota waits as event-resolving and includes only their remediation" do
    asset = MediaAsset.create!(media_target: target, filename: "quota.mp4", status: :enriched,
      editorial_review_required: false, error_message: "YouTube quota cooldown active")

    report = described_class.new.call(statuses: %w[blocked failed enriched])
    item = report[:items].find { |row| row[:asset_id] == asset.id }

    expect(item[:reason_code]).to eq("quota_wait")
    expect(item[:self_resolves]).to be(true)
    expect(item[:resolves_when]).to include("Quota resets")
  end

  it "does not put transcript, GPS, or source path data into routine blockage reports" do
    asset = MediaAsset.create!(media_target: target, filename: "private.mp4", status: :failed,
      editorial_review_required: false, file_path: "/private/location/private.mp4", transcript_text: "A private transcript phrase.",
      transcript_vtt: "WEBVTT", latitude: 41.0, longitude: -87.0, error_message: "Audio extraction failed")

    serialized = JSON.generate(described_class.new.call)

    expect(serialized).not_to include("private transcript phrase", "/private/location", "41.0", "-87.0")
    expect(serialized).to include("audio_stream_missing")
  end
end
