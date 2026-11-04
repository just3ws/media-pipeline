# frozen_string_literal: true

require "rails_helper"

RSpec.describe MediaIdentityBackfillService do
  it "fingerprints a resident original once and does not read online-only files" do
    target = MediaTarget.create!(slug: "backfill-fixture", series_name: "Backfill", playlist_id: "PLBackfill")
    file = Tempfile.new("backfill")
    file.write("resident bytes")
    file.flush
    resident = MediaAsset.create!(media_target: target, filename: "resident.mp4", file_path: file.path, status: :processed)
    remote_file = Tempfile.new("backfill-remote")
    remote_file.write("online-only placeholder")
    remote_file.flush
    remote = MediaAsset.create!(media_target: target, filename: "remote.mp4", file_path: remote_file.path, status: :enriched)
    allow(described_class).to receive(:file_provider_dataless?).and_return(false)
    allow(described_class).to receive(:file_provider_dataless?).with(remote.file_path).and_return(true)
    allow(Digest::SHA256).to receive(:file).and_call_original
    expect(Digest::SHA256).not_to receive(:file).with(remote.file_path)
    expect(described_class.call[:fingerprinted]).to eq(1)
    expect(resident.reload.content_sha256).to be_present
    expect(remote.reload.content_sha256).to be_nil
    expect(described_class.call[:fingerprinted]).to eq(0)
  ensure
    file&.close!
    remote_file&.close!
  end
end
