# frozen_string_literal: true

require "rails_helper"

RSpec.describe MediaContentIdentityService do
  it "skips a renamed byte-identical phone copy but accepts different content" do
    target = MediaTarget.create!(slug: "digest", series_name: "Digest", playlist_id: "PLDigest")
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
end
