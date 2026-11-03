# frozen_string_literal: true

require "rails_helper"

RSpec.describe MediaIdentityBackfillService do
  it "fingerprints a resident original once and does not read online-only files" do
    target = MediaTarget.create!(slug: "backfill-fixture", series_name: "Backfill", playlist_id: "PLBackfill")
    file = Tempfile.new("backfill")
    file.write("resident bytes")
    file.flush
    resident = MediaAsset.create!(media_target: target, filename: "resident.mp4", file_path: file.path, status: :processed)
    remote = MediaAsset.create!(media_target: target, filename: "remote.mp4", file_path: "#{file.path}.remote", status: :enriched)
    allow(File).to receive(:file?).and_call_original
    allow(File).to receive(:file?).with(remote.file_path).and_return(true)
    allow(Open3).to receive(:capture2).and_call_original
    allow(Open3).to receive(:capture2).with("stat", "-f", "%Sf", remote.file_path).and_return(["dataless", double(success?: true)])
    allow(Digest::SHA256).to receive(:file).and_call_original
    expect(Digest::SHA256).not_to receive(:file).with(remote.file_path)
    expect(described_class.call[:fingerprinted]).to eq(1)
    expect(resident.reload.content_sha256).to be_present
    expect(remote.reload.content_sha256).to be_nil
    expect(described_class.call[:fingerprinted]).to eq(0)
  ensure
    file&.close!
  end
end
