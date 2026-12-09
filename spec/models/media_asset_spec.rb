# frozen_string_literal: true

require "rails_helper"
require "tempfile"

# == Schema Information
#
# Table name: media_assets
#
#  id                  :integer          not null, primary key
#  description         :text
#  error_context       :text
#  error_message       :text
#  file_path           :string
#  file_size_bytes     :integer
#  filename            :string
#  lessons_learned     :text
#  privacy             :string
#  publication_notes   :text
#  published_at        :datetime
#  sidecar_data        :json
#  social_copy         :text
#  status              :string
#  tags                :json
#  title               :string
#  transcript_text     :text
#  transcript_vtt      :text
#  created_at          :datetime         not null
#  updated_at          :datetime         not null
#  media_target_id     :integer          not null
#  video_id            :string
#  youtube_playlist_id :string
#
# Indexes
#
#  index_media_assets_on_media_target_id  (media_target_id)
#
# Foreign Keys
#
#  media_target_id  (media_target_id => media_targets.id)
#
RSpec.describe MediaAsset, type: :model do
  let(:target) do
    MediaTarget.create!(
      slug: "test-series",
      series_name: "Test Series",
      playlist_id: "PLTestPlaylist1"
    )
  end

  describe "validations" do
    subject(:asset) do
      described_class.new(
        media_target: target,
        filename: "episode-01.mp4",
        file_path: "/var/media/episode-01.mp4"
      )
    end

    it "is valid with required attributes" do
      expect(asset).to be_valid
    end

    it "validates presence of filename" do
      asset.filename = nil
      expect(asset).not_to be_valid
      expect(asset.errors[:filename]).to include("can't be blank")
    end

    it "validates maximum title length of 100 characters" do
      asset.title = "A" * 101
      expect(asset).not_to be_valid
      expect(asset.errors[:title]).to include("is too long (maximum is 100 characters)")
    end

    it "validates maximum description length of 5000 characters" do
      asset.description = "D" * 5001
      expect(asset).not_to be_valid
      expect(asset.errors[:description]).to include("is too long (maximum is 5000 characters)")
    end
  end

  describe "AASM state machine" do
    let(:asset) do
      described_class.create!(
        media_target: target,
        filename: "walkthrough.mp4",
        file_path: "/var/media/walkthrough.mp4"
      )
    end

    it "starts in pending state" do
      expect(asset).to be_pending
    end

    it "transitions from pending to processing on begin_processing" do
      expect { asset.begin_processing! }.to change(asset, :status).from("pending").to("processing")
    end

    it "transitions from processing to uploaded on mark_uploaded" do
      asset.begin_processing!
      expect { asset.mark_uploaded! }.to change(asset, :status).from("processing").to("uploaded")
    end

    it "transitions from uploaded to processed on complete" do
      asset.begin_processing!
      asset.mark_uploaded!
      expect { asset.complete! }.to change(asset, :status).from("uploaded").to("processed")
    end

    it "transitions from processing directly to processed on complete" do
      asset.begin_processing!
      expect { asset.complete! }.to change(asset, :status).from("processing").to("processed")
    end

    it "transitions from processing to blocked on block_quota" do
      asset.begin_processing!
      expect { asset.block_quota! }.to change(asset, :status).from("processing").to("blocked")
    end

    it "transitions from processing to failed on fail_processing" do
      asset.begin_processing!
      expect { asset.fail_processing! }.to change(asset, :status).from("processing").to("failed")
    end

    it "re-queues blocked or failed assets to pending via queue_for_ingest" do
      asset.begin_processing!
      asset.block_quota!
      expect { asset.queue_for_ingest! }.to change(asset, :status).from("blocked").to("pending")
    end
  end

  describe "scopes" do
    let!(:pending_asset) do
      described_class.create!(
        media_target: target,
        filename: "pending.mp4",
        status: "pending"
      )
    end

    let!(:processing_asset) do
      described_class.create!(
        media_target: target,
        filename: "processing.mp4",
        status: "processing"
      )
    end

    let!(:processed_asset) do
      described_class.create!(
        media_target: target,
        filename: "processed.mp4",
        status: "processed"
      )
    end

    let!(:failed_asset) do
      described_class.create!(
        media_target: target,
        filename: "failed.mp4",
        status: "failed"
      )
    end

    it ".queued returns pending and blocked assets" do
      expect(described_class.queued).to include(pending_asset)
      expect(described_class.queued).not_to include(processing_asset, processed_asset, failed_asset)
    end

    it ".in_flight returns processing assets" do
      expect(described_class.in_flight).to contain_exactly(processing_asset)
    end

    it ".completed returns processed assets" do
      expect(described_class.completed).to contain_exactly(processed_asset)
    end

    it ".errored returns failed assets" do
      expect(described_class.errored).to contain_exactly(failed_asset)
    end
  end

  describe "publication propagation and sidecar export" do
    let(:asset) do
      described_class.create!(
        media_target: target,
        filename: "presentation.mp4",
        status: "processed",
        title: "SCMC Presentation",
        description: "Making the rules legible",
        tags: ["ruby", "architecture"],
        video_id: "vid_999",
        social_copy: "Mastodon post blurb",
        lessons_learned: "Clear architecture reduces team anxiety."
      )
    end

    it "#sync_to_youtube! calls YouTube API client" do
      client = instance_double(YoutubeClient)
      expect(client).to receive(:update_video).with(
        "vid_999",
        hash_including("snippet", "status")
      ).and_return({ "id" => "vid_999" })

      expect(asset.sync_to_youtube!(client: client)).to eq({ "id" => "vid_999" })
    end

    it "#sync_to_youtube! includes recordingDetails when recorded_at is present" do
      asset.update!(recorded_at: Time.utc(2014, 4, 22, 0, 0, 0))
      client = instance_double(YoutubeClient)
      expect(client).to receive(:update_video).with(
        "vid_999",
        hash_including(
          "snippet",
          "status",
          "recordingDetails" => { "recordingDate" => "2014-04-22T00:00:00Z" }
        )
      ).and_return({ "id" => "vid_999" })

      expect(asset.sync_to_youtube!(client: client)).to eq({ "id" => "vid_999" })
    end

    it "#export_sidecar_yaml! writes structured yaml" do
      Dir.mktmpdir do |dir|
        dest = File.join(dir, "presentation.yml")
        expect(asset.export_sidecar_yaml!(dest)).to be true
        expect(File.exist?(dest)).to be true

        data = YAML.load_file(dest)
        expect(data["title"]).to eq("SCMC Presentation")
        expect(data["social_copy"]).to eq("Mastodon post blurb")
        expect(data["lessons_learned"]).to eq("Clear architecture reduces team anxiety.")
      end
    end

    it "#knowledge_payload returns structured datalake context" do
      payload = asset.knowledge_payload
      expect(payload["video_id"]).to eq("vid_999")
      expect(payload["title"]).to eq("SCMC Presentation")
      expect(payload["lessons_learned"]).to eq("Clear architecture reduces team anxiety.")
    end

    it "#transition_queue_dir! moves file and companion sidecar to new queue directory" do
      Dir.mktmpdir do |base_dir|
        target_dir = File.join(base_dir, "test-series")
        pending_dir = File.join(target_dir, "pending")
        FileUtils.mkdir_p(pending_dir)

        sample_video = File.join(pending_dir, "video1.mp4")
        File.write(sample_video, "video data")
        sidecar = File.join(pending_dir, "video1.yml")
        File.write(sidecar, "title: test")

        test_asset = described_class.create!(
          media_target: target,
          filename: "video1.mp4",
          file_path: sample_video,
          status: :pending
        )

        new_path = test_asset.transition_queue_dir!("processing")
        expect(new_path).to eq(File.join(target_dir, "processing", "video1.mp4"))
        expect(File.exist?(new_path)).to be true
        expect(File.exist?(File.join(target_dir, "processing", "video1.yml"))).to be true
        expect(File.exist?(sample_video)).to be false
        expect(test_asset.reload.file_path).to eq(new_path)
      end
    end

    it "#restore_to_pending! relocates file to pending and clears error artifacts" do
      Dir.mktmpdir do |base_dir|
        target_dir = File.join(base_dir, "test-series")
        failed_dir = File.join(target_dir, "failed")
        FileUtils.mkdir_p(failed_dir)

        sample_video = File.join(failed_dir, "video1.mp4")
        File.write(sample_video, "video data")
        err_log = File.join(failed_dir, "video1.mp4.error.log")
        File.write(err_log, "error trace")

        test_asset = described_class.create!(
          media_target: target,
          filename: "video1.mp4",
          file_path: sample_video,
          status: :failed
        )

        test_asset.restore_to_pending!
        expect(File.exist?(File.join(target_dir, "pending", "video1.mp4"))).to be true
        expect(File.exist?(err_log)).to be false
      end
    end
  end

  describe "source_storage" do
    it "separates persistent content identity from local file residency" do
      file = Tempfile.new("media-source")
      file.write("source bytes")
      file.flush
      asset = described_class.create!(media_target: target, filename: "source.mp4", file_path: file.path,
        content_sha256: Digest::SHA256.hexdigest("source bytes"))

      storage = asset.source_storage

      expect(storage.dig(:content_identity, :sha256)).to eq(Digest::SHA256.hexdigest("source bytes"))
      expect(storage.dig(:local_residency, :state)).to eq("local")
      expect(storage.dig(:local_residency, :device)).to eq(File.stat(file.path).dev)
      expect(storage.dig(:local_residency, :inode)).to eq(File.stat(file.path).ino)
      expect(storage).not_to have_key(:identity)
    ensure
      file&.close!
    end
  end
end
