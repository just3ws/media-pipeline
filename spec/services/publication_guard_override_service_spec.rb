# frozen_string_literal: true

require "rails_helper"

RSpec.describe PublicationGuardOverrideService do
  let(:target) { MediaTarget.create!(slug: "override-test", series_name: "Override Test", playlist_id: "PLTest123") }

  it "records the selected rule and reason, then returns the asset to dispatch" do
    Dir.mktmpdir("guard-override") do |root|
      source = File.join(root, "blocked", "silent.mp4")
      FileUtils.mkdir_p(File.dirname(source))
      File.write(source, "silent video")
      asset = MediaAsset.create!(media_target: target, filename: "silent.mp4", status: :failed,
        editorial_review_required: false, file_path: source, error_message: "Transcription required")
      allow(PublishDispatchJob).to receive(:perform_later)

      described_class.new.call(asset: asset, rule: "missing_transcription", rationale: "The video is intentionally silent.")

      asset.reload
      expect(asset.status).to eq("enriched")
      expect(asset.sidecar_data.dig("publication_guard_overrides", 0, "rule")).to eq("missing_transcription")
      expect(asset.media_asset_events.where(event_type: "publication_guard_bypassed").first.details["rationale"]).to eq("The video is intentionally silent.")
      expect(asset.file_path).to end_with("/enriched/silent.mp4")
      expect(PublishDispatchJob).to have_received(:perform_later)
    end
  end

  it "refuses to override a different rule or a transcription guard with another blocker" do
    asset = MediaAsset.create!(media_target: target, filename: "held.mp4", status: :blocked,
      editorial_review_required: true, file_path: "/tmp/held.mp4", error_message: "Editorial review required")
    expect(PublishDispatchJob).not_to receive(:perform_later)

    expect { described_class.new.call(asset:, rule: "editorial_review", rationale: "Proceed") }.to raise_error(ArgumentError, /Only the missing-transcription/)
    expect { described_class.new.call(asset:, rule: "missing_transcription", rationale: "Proceed") }.to raise_error(ArgumentError, /Another non-bypassable/)
  end

  it "requires both no-audio guards and records their paired exception" do
    Dir.mktmpdir("guard-audio-override") do |root|
      source = File.join(root, "failed", "silent.mp4")
      FileUtils.mkdir_p(File.dirname(source))
      File.write(source, "silent video")
      asset = MediaAsset.create!(media_target: target, filename: "silent.mp4", status: :failed,
        editorial_review_required: false, file_path: source, error_message: "ffmpeg audio extraction failed: no stream")
      allow(PublishDispatchJob).to receive(:perform_later)

      described_class.new.call(asset:, rule: "missing_audio_and_transcription", rationale: "No audio track is present by design.")

      asset.reload
      expect(asset.status).to eq("enriched")
      bypass_event = asset.media_asset_events.where(event_type: "publication_guard_bypassed").order(created_at: :desc, id: :desc).first
      expect(bypass_event.details.to_h.stringify_keys["rule"]).to eq("missing_audio_and_transcription")
      expect(PublishDispatchJob).to have_received(:perform_later)
    end
  end
end
