# frozen_string_literal: true

require "rails_helper"

RSpec.describe MediaDuplicateEvidenceService do
  let(:target) do
    MediaTarget.create!(slug: "duplicate-evidence", series_name: "Duplicate Evidence", playlist_id: "PLDuplicateEvidence")
  end

  def build_pair(left_attributes: {}, right_attributes: {})
    left = MediaAsset.create!({
      media_target: target,
      filename: "VID_20261120_081500.mp4",
      file_size_bytes: 100
    }.merge(left_attributes))
    right = MediaAsset.create!({
      media_target: target,
      filename: "VID_20261120_081500 (1).mp4",
      file_size_bytes: 100
    }.merge(right_attributes))
    [left, right]
  end

  it "scores cheap catalog evidence without reading a media file" do
    left, right = build_pair
    result = described_class.new.call(asset_ids: [left.id, right.id], level: "catalog")[:candidates].first

    expect(result.dig(:evidence, :normalized_filename_match)).to be(true)
    expect(result.dig(:evidence, :recorded_size_match)).to be(true)
    expect(result.dig(:score, :value)).to eq(35)
    expect(result.dig(:score, :confidence)).to eq("low")
    expect(result.dig(:score, :points_by_tier, "catalog")).to eq(35)
  end

  it "scores already-stored media metadata without exposing location fields" do
    left, right = build_pair(
      left_attributes: {
        duration_seconds: 20.0, recorded_at: Time.utc(2026, 11, 20, 14, 15),
        exif_metadata: { "format_name" => "mp4", "bit_rate" => "1000", "encoder" => "camera", "model" => "phone", "location_raw" => "+41.0-87.0/" }
      },
      right_attributes: {
        duration_seconds: 20.1, recorded_at: Time.utc(2026, 11, 20, 14, 15, 1),
        exif_metadata: { "format_name" => "mp4", "bit_rate" => "1005", "encoder" => "camera", "model" => "phone", "location_raw" => "+42.0-88.0/" }
      }
    )

    result = described_class.new.call(asset_ids: [left.id, right.id], level: "stored")[:candidates].first

    expect(result.dig(:score, :points_by_tier, "stored_media")).to eq(31)
    expect(result.dig(:evidence, :stored_duration_match)).to be(true)
    expect(result.dig(:evidence, :stored_recorded_time_match)).to be(true)
    expect(result.dig(:stored_media, :safe_metadata_fields_present).flatten).not_to include("location_raw")
  end

  it "gates media reads and hashes when weighted metadata reaches high confidence" do
    attributes = {
      duration_seconds: 20.0,
      recorded_at: Time.utc(2026, 11, 20, 14, 15),
      exif_metadata: { "format_name" => "mp4", "bit_rate" => "1000", "encoder" => "camera", "model" => "phone" }
    }
    left, right = build_pair(left_attributes: attributes, right_attributes: attributes)
    service = described_class.new
    filesystem = { storage_state: "local", actual_size_bytes: 100, allocated_bytes: 100, modified_at: "2026-11-20T14:15:00.000000Z" }
    allow(service).to receive(:filesystem_evidence).and_return(filesystem)
    expect(service).not_to receive(:media_evidence)

    result = service.call(asset_ids: [left.id, right.id], level: "hash", max_bytes: 1_000)[:candidates].first

    expect(result.dig(:score, :confidence)).to eq("high")
    expect(result.dig(:gated, :reason)).to eq("high_confidence_threshold_met")
    expect(result.dig(:gated, :hash_skipped)).to be(true)
    expect(result[:hashes]).to be_nil
  end

  it "refuses to hydrate or hash online-only sources even when force-hash is supplied" do
    left, right = build_pair
    service = described_class.new
    online = { storage_state: "online_only", actual_size_bytes: 100, allocated_bytes: 0, modified_at: "2026-11-20T14:15:00.000000Z" }
    allow(service).to receive(:filesystem_evidence).and_return(online)
    expect(service).not_to receive(:media_evidence)

    result = service.call(asset_ids: [left.id, right.id], level: "hash", max_bytes: 1_000, force_hash: true)[:candidates].first

    expect(result.dig(:gated, :reason)).to eq("source_not_local_no_hydration_attempted")
    expect(result[:hashes]).to be_nil
  end

  it "hashes two explicit resident files only when they fall below the confidence gate" do
    left_file = Tempfile.new("duplicate-left")
    right_file = Tempfile.new("duplicate-right")
    left_file.write("same bytes")
    right_file.write("same bytes")
    left_file.flush
    right_file.flush
    left, right = build_pair(
      left_attributes: { file_path: left_file.path, file_size_bytes: File.size(left_file.path) },
      right_attributes: { file_path: right_file.path, file_size_bytes: File.size(right_file.path) }
    )
    service = described_class.new
    allow(service).to receive(:filesystem_evidence) do |asset|
      stat = File.stat(asset.file_path)
      { storage_state: "local", actual_size_bytes: stat.size, allocated_bytes: stat.blocks * 512, modified_at: stat.mtime.utc.iso8601(6) }
    end
    allow(service).to receive(:media_evidence).and_return({ ffprobe: nil, exiftool: nil, exiftool_available: false })

    result = service.call(asset_ids: [left.id, right.id], level: "hash", max_bytes: 100, force_hash: true)[:candidates].first

    expect(result[:assessment]).to eq("hash_confirmed_same_content")
    expect(result.dig(:score, :byte_identity)).to eq("confirmed_same")
    expect(result[:bytes_read_estimate]).to eq(20)
  ensure
    left_file&.close!
    right_file&.close!
  end

  it "requires two IDs, an explicit read budget, and explicit override to hash above the confidence gate" do
    expect { described_class.new.call(level: "hash", max_bytes: 1_000) }
      .to raise_error(ArgumentError, /exactly two/)
    expect { described_class.new.call(level: "hash", asset_ids: [1, 2]) }
      .to raise_error(ArgumentError, /read budget/)
    expect { described_class.new.call(level: "catalog", force_hash: true) }
      .to raise_error(ArgumentError, /only with --level hash/)
  end
end
