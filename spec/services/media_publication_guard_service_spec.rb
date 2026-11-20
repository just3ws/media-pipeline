# frozen_string_literal: true

require "rails_helper"

RSpec.describe MediaPublicationGuardService do
  let(:target) { MediaTarget.create!(slug: "guard-test", series_name: "Guard Test", playlist_id: "PLTest123") }

  it "offers only a rationale-recorded transcription bypass when that is the sole guard" do
    asset = MediaAsset.create!(media_target: target, filename: "silent.mp4", status: :failed,
      editorial_review_required: false, file_path: "/tmp/silent.mp4", error_message: "Transcription required")

    report = described_class.new.call(asset)

    expect(report[:transcription_bypass_available]).to be(true)
    expect(report[:blocking_guards].map { |guard| guard[:key] }).to eq(["missing_transcription"])
  end

  it "does not offer a transcription bypass when another review guard is active" do
    asset = MediaAsset.create!(media_target: target, filename: "held.mp4", status: :blocked,
      editorial_review_required: true, file_path: "/tmp/held.mp4", error_message: "Editorial review required")

    report = described_class.new.call(asset)

    expect(report[:transcription_bypass_available]).to be(false)
    expect(report[:blocking_guards].map { |guard| guard[:key] }).to include("editorial_review")
  end

  it "offers the paired audio and transcription exception only for an isolated no-audio failure" do
    asset = MediaAsset.create!(media_target: target, filename: "silent.mp4", status: :failed,
      editorial_review_required: false, file_path: "/tmp/silent.mp4", error_message: "ffmpeg audio extraction failed: no stream")

    report = described_class.new.call(asset)

    expect(report[:blocking_guards].map { |guard| guard[:key] }).to contain_exactly("missing_audio_stream", "missing_transcription")
    expect(report[:transcription_bypass_available]).to be(true)
    expect(report[:transcription_bypass_rule]).to eq("missing_audio_and_transcription")
  end

  it "requires both the sidecar rule record and a corresponding audit event to recognize a bypass" do
    asset = MediaAsset.create!(media_target: target, filename: "recorded.mp4", status: :enriched,
      editorial_review_required: false, sidecar_data: { "publication_guard_overrides" => [{ "rule" => "missing_transcription", "active" => true }] })

    expect(described_class.new.bypass_active?(asset, "missing_transcription")).to be(false)
    asset.record_event!("publication_guard_bypassed", details: { "rule" => "missing_transcription" })
    expect(described_class.new.bypass_active?(asset, "missing_transcription")).to be(true)
  end
end
