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

    it "continues scanning and enqueuing hydration even when YouTube quota is in cooldown" do
      allow(YoutubeQuotaService).to receive(:in_cooldown?).and_return(true)
      allow_any_instance_of(described_class).to receive(:find_first_eligible_candidate).and_return([target, "/tmp/candidate.mp4"])
      allow_any_instance_of(described_class).to receive(:available_disk_space_bytes).and_return(20.gigabytes)
      allow(File).to receive(:size).with("/tmp/candidate.mp4").and_return(50_000_000)

      expect { described_class.new.perform }
        .to have_enqueued_job(HydrateMediaAssetJob)
    end
  end

  describe "direct pending intake" do
    let(:root) { Dir.mktmpdir("direct_pending_intake") }
    let(:pending_path) { File.join(root, target.slug, "pending", "VID_20261114_090000 (1).mp4") }
    let(:job) { described_class.new }

    before do
      FileUtils.mkdir_p(File.dirname(pending_path))
      FileUtils.cp(Rails.root.join("spec/fixtures/media/pipeline-smoke-test.mp4"), pending_path)
      allow(job).to receive(:find_intake_roots).and_return([root])
      allow(job).to receive(:available_disk_space_bytes).and_return(20.gigabytes)
    end

    after { FileUtils.rm_rf(root) }

    it "filters a manually moved duplicate during verified hydration before enrichment" do
      canonical = MediaAsset.create!(media_target: target, filename: "original.mp4", status: :processed,
        content_sha256: Digest::SHA256.file(pending_path).hexdigest)

      expect { job.perform }.to have_enqueued_job(HydrateMediaAssetJob)
      asset = MediaAsset.find_by!(filename: File.basename(pending_path))
      hydrator = HydrateMediaAssetJob.new
      allow(hydrator).to receive(:stage_working_file).and_return(asset.file_path)
      allow(hydrator).to receive(:release_working_file)

      expect { hydrator.perform(asset.id) }.not_to have_enqueued_job(EnrichMediaAssetJob)
      expect(asset.reload).to be_duplicate
      expect(asset.duplicate_of_id).to eq(canonical.id)
      expect(File).to exist(asset.file_path)
    end

    it "holds uncertain legacy identity before enrichment and retains the source" do
      MediaAsset.create!(media_target: target, filename: "unavailable-archive.mp4", status: :processed,
        file_size_bytes: File.size(pending_path), file_path: File.join(root, "unavailable.mp4"))
      job.perform
      asset = MediaAsset.find_by!(filename: File.basename(pending_path))
      hydrator = HydrateMediaAssetJob.new
      allow(hydrator).to receive(:stage_working_file).and_return(asset.file_path)
      allow(hydrator).to receive(:release_working_file)

      expect { hydrator.perform(asset.id) }.not_to have_enqueued_job(EnrichMediaAssetJob)
      expect(asset.reload).to be_blocked
      expect(File).to exist(asset.file_path)
    end

    it "leaves uploads in staged untouched" do
      staged_path = pending_path.sub("/pending/", "/staged/")
      FileUtils.mkdir_p(File.dirname(staged_path))
      FileUtils.mv(pending_path, staged_path)

      expect { job.perform }.not_to have_enqueued_job(HydrateMediaAssetJob)
      expect(File).to exist(staged_path)
      expect(MediaAsset.find_by(filename: File.basename(staged_path))).to be_nil
    end

    %w[uploaded processed enriched publishing hydrating enriching processing blocked failed canceled duplicate].each do |status|
      it "does not reclaim a #{status} asset from a pending path" do
        MediaAsset.create!(media_target: target, filename: File.basename(pending_path), status: status)

        expect(job.send(:find_first_eligible_candidate, [[target, pending_path]])).to be_nil
        expect(File).to exist(pending_path)
      end
    end

    it "preserves a pending cancellation request" do
      MediaAsset.create!(media_target: target, filename: File.basename(pending_path), status: :pending,
        cancel_requested_at: Time.current)

      expect(job.send(:find_first_eligible_candidate, [[target, pending_path]])).to be_nil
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

    it "defers a same-size file that is still being rewritten" do
      temp_file.write("initial")
      temp_file.flush
      modified_at = File.mtime(temp_file.path)
      allow(File).to receive(:mtime).with(temp_file.path).and_return(modified_at, modified_at + 1)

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
