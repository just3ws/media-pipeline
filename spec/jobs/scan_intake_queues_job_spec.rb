# frozen_string_literal: true

require "rails_helper"

RSpec.describe ScanIntakeQueuesJob, type: :job do
  let(:target) { MediaTarget.create!(slug: "test-series", series_name: "Test Series", playlist_id: "PLTest123") }

  describe "#perform" do
    it "throttles and enqueues zero jobs when an asset is already in flight" do
      MediaAsset.create!(
        media_target: target,
        filename: "in_flight.mp4",
        status: :processing
      )

      expect(EnrichMediaAssetJob).not_to receive(:perform_later)
      result = described_class.new.perform
      expect(result).to eq(0)
    end

    it "throttles when an asset is already pending" do
      MediaAsset.create!(
        media_target: target,
        filename: "waiting.mp4",
        status: :pending
      )

      expect(EnrichMediaAssetJob).not_to receive(:perform_later)
      result = described_class.new.perform
      expect(result).to eq(0)
    end

    it "continues scanning and enqueuing EnrichMediaAssetJob even when YouTube quota is in cooldown" do
      allow(YoutubeQuotaService).to receive(:in_cooldown?).and_return(true)
      allow_any_instance_of(described_class).to receive(:find_first_eligible_candidate).and_return([target, "/tmp/candidate.mp4"])
      allow_any_instance_of(described_class).to receive(:available_disk_space_bytes).and_return(20.gigabytes)
      allow(File).to receive(:size).with("/tmp/candidate.mp4").and_return(50_000_000)

      expect { described_class.new.perform }
        .to have_enqueued_job(EnrichMediaAssetJob)
    end
  end

  describe "#stable_file?" do
    let(:job) { described_class.new }
    let(:temp_file) { Tempfile.new(["sample", ".mp4"]) }

    after { temp_file.unlink }

    it "returns true when file size remains stable and positive across samples" do
      temp_file.write("sample video payload")
      temp_file.flush

      expect(job.send(:stable_file?, temp_file.path)).to be true
    end

    it "returns false when file is zero bytes" do
      temp_file.flush
      expect(job.send(:stable_file?, temp_file.path)).to be false
    end

    it "returns false when file size changes between samples" do
      temp_file.write("initial")
      temp_file.flush

      allow(File).to receive(:size).and_call_original
      allow(File).to receive(:size).with(temp_file.path).and_return(100, 200)

      expect(job.send(:stable_file?, temp_file.path)).to be false
    end
  end

  describe "#file_age_timestamp" do
    let(:job) { described_class.new }

    it "parses recording timestamp directly from camera filename" do
      ts = job.send(:file_age_timestamp, "/path/to/VID_20261022_105246955.mp4")
      expect(ts).to eq(Time.utc(2026, 10, 22, 10, 52, 46))
    end

    it "falls back to birthtime or mtime when filename does not have camera timestamp" do
      temp = Tempfile.new(["arbitrary_name", ".mp4"])
      expect(job.send(:file_age_timestamp, temp.path)).to be_a(Time)
      temp.close
      temp.unlink
    end
  end
end
