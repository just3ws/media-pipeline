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

  it "preserves an identity review hold when a cached fingerprint is registered again" do
    file = Tempfile.new("cached_digest")
    file.write("uncertain legacy identity")
    file.flush
    MediaAsset.create!(media_target: target, filename: "legacy.mp4", status: :processed,
      file_size_bytes: File.size(file.path), file_path: "/unavailable/legacy.mp4")
    asset = MediaAsset.create!(media_target: target, filename: "incoming.mp4", status: :hydrating,
      file_size_bytes: File.size(file.path), content_sha256: Digest::SHA256.file(file.path).hexdigest)

    expect(described_class.register!(asset, file.path)).to be(false)
    expect(asset.reload).to be_blocked
  ensure
    file&.close!
  end

  it "does not infer identical content from an unavailable archive with matching name and size" do
    file = Tempfile.new("unverified_digest")
    file.write("new recording bytes")
    file.flush
    MediaAsset.create!(media_target: target, filename: "camera.mp4", status: :processed,
      file_size_bytes: File.size(file.path), file_path: "/unavailable/camera.mp4")
    asset = MediaAsset.create!(media_target: target, filename: "camera (1).mp4", status: :hydrating,
      file_size_bytes: File.size(file.path))

    expect(described_class.register!(asset, file.path)).to be(false)
    expect(asset.reload).to be_blocked
    expect(asset.duplicate_of_id).to be_nil
  ensure
    file&.close!
  end

  it "transfers a cached fingerprint to an established canonical asset without violating uniqueness" do
    file = Tempfile.new("canonical_transfer")
    file.write("canonical media bytes")
    file.flush
    canonical = MediaAsset.create!(media_target: target, filename: "original.mp4", status: :processed,
      file_size_bytes: File.size(file.path), file_path: file.path)
    asset = MediaAsset.create!(media_target: target, filename: "copy.mp4", status: :hydrating,
      content_sha256: Digest::SHA256.file(file.path).hexdigest)

    expect(described_class.register!(asset, file.path)).to be(false)
    expect(asset.reload).to be_duplicate
    expect(asset.content_sha256).to be_nil
    expect(asset.duplicate_of_id).to eq(canonical.id)
    expect(canonical.reload.content_sha256).to eq(Digest::SHA256.file(file.path).hexdigest)
  ensure
    file&.close!
  end

  it "resolves a different same-size legacy copy whose digest already has a canonical owner" do
    incoming = Tempfile.new("incoming_identity")
    other = Tempfile.new("other_identity")
    incoming.write("aaaa")
    other.write("bbbb")
    incoming.flush
    other.flush
    canonical = MediaAsset.create!(media_target: target, filename: "other-canonical.mp4", status: :processed,
      content_sha256: Digest::SHA256.file(other.path).hexdigest)
    legacy = MediaAsset.create!(media_target: target, filename: "other-legacy.mp4", status: :processed,
      file_path: other.path, file_size_bytes: 4)
    asset = MediaAsset.create!(media_target: target, filename: "incoming.mp4", status: :hydrating)

    expect(described_class.register!(asset, incoming.path)).to be(true)
    expect(legacy.reload.duplicate_of_id).to eq(canonical.id)
    expect(asset.reload.content_sha256).to eq(Digest::SHA256.file(incoming.path).hexdigest)
  ensure
    incoming&.close!
    other&.close!
  end

  it "preserves an established published canonical when resolving a different same-size digest" do
    incoming = Tempfile.new("incoming_identity")
    other = Tempfile.new("published_identity")
    incoming.write("aaaa")
    other.write("bbbb")
    incoming.flush
    other.flush
    pending_copy = MediaAsset.create!(media_target: target, filename: "other-copy.mp4",
      content_sha256: Digest::SHA256.file(other.path).hexdigest)
    published = MediaAsset.create!(media_target: target, filename: "published.mp4", status: :processed,
      file_path: other.path, file_size_bytes: 4, video_id: "published_video")
    asset = MediaAsset.create!(media_target: target, filename: "incoming.mp4", status: :hydrating)

    expect(described_class.register!(asset, incoming.path)).to be(true)
    expect(published.reload).to be_processed
    expect(published.content_sha256).to eq(Digest::SHA256.file(other.path).hexdigest)
    expect(pending_copy.reload.duplicate_of_id).to eq(published.id)
  ensure
    incoming&.close!
    other&.close!
  end

  it "does not read a dataless source through a non-CloudStorage alias" do
    file = Tempfile.new("aliased_placeholder")
    file.write("placeholder metadata")
    file.flush
    stat = File.stat(file.path)
    allow(File).to receive(:stat).with(file.path).and_return(stat)
    allow(stat).to receive(:blocks).and_return(0)

    expect(described_class.local_file_readable?(file.path)).to be(false)
  ensure
    file&.close!
  end
end
