# frozen_string_literal: true

require "rails_helper"
require "tmpdir"

RSpec.describe YoutubeQuotaService do
  let(:test_cooldown_file) { Rails.root.join("tmp/test_quota_cooldown.json").to_s }

  before do
    stub_const("YoutubeQuotaService::COOLDOWN_FILE", test_cooldown_file)
    FileUtils.rm_f(test_cooldown_file)
  end

  after do
    FileUtils.rm_f(test_cooldown_file)
  end

  describe ".next_reset_time" do
    it "computes the next 00:00:00 PT reset time" do
      reset = described_class.next_reset_time
      expect(reset).to be_a(Time).or be_a(ActiveSupport::TimeWithZone)
      expect(reset.hour).to eq(0)
      expect(reset.min).to eq(0)
      expect(reset.sec).to eq(0)
      expect(reset.time_zone.name).to eq("America/Los_Angeles")
    end
  end

  describe ".in_cooldown?" do
    it "returns false when cooldown file does not exist" do
      expect(described_class.in_cooldown?).to be false
    end

    it "returns true when current time is before resets_at" do
      future_time = 2.hours.from_now.utc.iso8601
      File.write(test_cooldown_file, JSON.dump({ "resets_at" => future_time }))
      expect(described_class.in_cooldown?).to be true
    end

    it "returns false when resets_at has passed" do
      past_time = 2.hours.ago.utc.iso8601
      File.write(test_cooldown_file, JSON.dump({ "resets_at" => past_time }))
      expect(described_class.in_cooldown?).to be false
    end
  end

  describe ".record_cooldown!" do
    it "persists cooldown marker file with next reset time" do
      reset = described_class.record_cooldown!("upstream_quota_blocked", "Quota exceeded")
      expect(File.exist?(test_cooldown_file)).to be true
      data = JSON.parse(File.read(test_cooldown_file))
      expect(data["reason"]).to eq("upstream_quota_blocked")
      expect(data["diagnostic"]).to eq("Quota exceeded")
      expect(data["resets_at"]).to eq(reset.utc.iso8601)
    end
  end

  describe ".record_spend! and .can_afford?" do
    let(:test_ledger_file) { Rails.root.join("tmp/test_quota_ledger.json").to_s }

    before do
      allow(described_class).to receive(:ledger_file).and_return(test_ledger_file)
      FileUtils.rm_f(test_ledger_file)
    end

    after do
      FileUtils.rm_f(test_ledger_file)
    end

    it "records units spent in ledger JSON keyed by PT date" do
      described_class.record_spend!(1600, operation: "upload_video")
      expect(File.exist?(test_ledger_file)).to be true
      expect(described_class.current_spent_units).to eq(1600)
      expect(described_class.remaining_units).to eq(8400)
    end

    it "evaluates can_afford? based on remaining units and required operation costs" do
      expect(described_class.can_afford?(:publish)).to be true
      described_class.record_spend!(7899, operation: "bulk_uploads")
      expect(described_class.remaining_units).to eq(2101)
      expect(described_class.can_afford?(:publish)).to be true
      described_class.record_spend!(1601, operation: "bulk_uploads")
      expect(described_class.remaining_units).to eq(500)
      # Publish reserves 501 endpoint units, plus a separate insert call.
      expect(described_class.can_afford?(:publish)).to be false
    end
  end

  describe ".unblock_expired_assets!" do
    let(:target) { MediaTarget.create!(series_name: "Errata", slug: "errata", channel_handle: "@whoistechcmty", playlist_id: "PL123") }

    before do
      allow(described_class).to receive(:unblock_maildir_queues!).and_return(0)
    end

    it "does not unblock assets while cooldown is still active" do
      future_time = 2.hours.from_now.utc.iso8601
      File.write(test_cooldown_file, JSON.dump({ "resets_at" => future_time }))
      asset = MediaAsset.create!(media_target: target, filename: "video.mp4", status: :blocked)

      count = described_class.unblock_expired_assets!
      expect(count).to eq(0)
      expect(asset.reload.status).to eq("blocked")
    end

    it "unblocks blocked assets and clears cooldown file when expired" do
      past_time = 10.minutes.ago.utc.iso8601
      File.write(test_cooldown_file, JSON.dump({ "resets_at" => past_time }))
      asset = MediaAsset.create!(media_target: target, filename: "video.mp4", status: :blocked)
      asset.record_event!("quota_deferred", from_status: "publishing", to_status: "blocked")

      count = described_class.unblock_expired_assets!
      expect(count).to eq(1)
      expect(asset.reload.status).to eq("pending")
      expect(asset.error_message).to be_nil
      expect(File.exist?(test_cooldown_file)).to be false
    end
  end

  describe "filesystem quota recovery" do
    it "leaves editorial/title blocked and cancellation-requested files and sidecars in blocked/" do
      Dir.mktmpdir("quota-recovery") do |root|
        target = MediaTarget.create!(series_name: "Quota fixture", slug: "quota-fixture", playlist_id: "PLQuota")
        blocked = File.join(root, target.slug, "blocked")
        FileUtils.mkdir_p(blocked)
        source = File.join(blocked, "held.mp4")
        sidecar = File.join(blocked, "held.card.md")
        File.write(source, "fixture")
        File.write(sidecar, "# Held Card")
        MediaAsset.create!(media_target: target, filename: "held.mp4", status: :blocked,
          error_message: "Editorial review required")
        allow(PipelineConfigService).to receive(:intake_roots).and_return([root])

        expect(described_class.send(:unblock_maildir_queues!)).to eq(0)
        expect(File.exist?(source)).to be(true)
        expect(File.exist?(sidecar)).to be(true)
        expect(File.exist?(File.join(root, target.slug, "pending", "held.mp4"))).to be(false)
      end
    end
  end
end
