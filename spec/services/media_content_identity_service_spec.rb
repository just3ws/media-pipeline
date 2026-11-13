# frozen_string_literal: true

require "rails_helper"

RSpec.describe MediaContentIdentityService do
  let(:target) { MediaTarget.create!(slug: "digest", series_name: "Digest", playlist_id: "PLDigest") }

  it "skips a renamed byte-identical phone copy but accepts different content" do
    file = Tempfile.new("digest")
    file.write("same video bytes")
    file.flush
    first = MediaAsset.create!(media_target: target, filename: "phone.mp4")
    other = MediaAsset.create!(media_target: target, filename: "renamed (1).mp4")
    expect(described_class.register!(first, file.path)).to be(true)
    expect(described_class.register!(other, file.path)).to be(false)
    expect(other.reload).to be_duplicate
    expect(other.duplicate_of_id).to eq(first.id)
    expect(first.reload.status).to eq("pending")
  ensure
    file&.close!
  end

  it "promotes clean canonical asset over copy suffix when canonical arrives second" do
    file = Tempfile.new("ranking")
    file.write("shared payload data")
    file.flush

    copy = MediaAsset.create!(media_target: target, filename: "VID_20261109_095854 (1).mp4")
    clean = MediaAsset.create!(media_target: target, filename: "VID_20261109_095854.mp4")

    expect(described_class.register!(copy, file.path)).to be(true)
    expect(described_class.register!(clean, file.path)).to be(true)

    expect(clean.reload.status).to eq("pending")
    expect(clean.duplicate_of_id).to be_nil
    expect(copy.reload).to be_duplicate
    expect(copy.duplicate_of_id).to eq(clean.id)
  ensure
    file&.close!
  end

  it "identifies duplicate copy filenames and extracts canonical stems" do
    expect(described_class.duplicate_copy_filename?("VID_20261109_095854 (1).mp4")).to be(true)
    expect(described_class.duplicate_copy_filename?("VID_20261109_095854 (2).mp4")).to be(true)
    expect(described_class.duplicate_copy_filename?("video copy.mp4")).to be(true)
    expect(described_class.duplicate_copy_filename?("VID_20261109_095854.mp4")).to be(false)

    expect(described_class.canonical_filename("VID_20261109_095854 (1).mp4")).to eq("VID_20261109_095854.mp4")
    expect(described_class.canonical_filename("VID_20261109_095854.mp4")).to eq("VID_20261109_095854.mp4")
  end
end
