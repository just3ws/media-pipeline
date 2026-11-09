# frozen_string_literal: true

require "rails_helper"

RSpec.describe RoundRobinPublishSelectorService do
  let(:temp_dir) { Dir.mktmpdir("round_robin_spec") }
  let(:state_file) { File.join(temp_dir, "publish_round_robin.json") }

  let!(:target_a) do
    MediaTarget.create!(slug: "playlist-a", series_name: "Playlist A", playlist_id: "PL_A")
  end
  let!(:target_b) do
    MediaTarget.create!(slug: "playlist-b", series_name: "Playlist B", playlist_id: "PL_B")
  end
  let!(:target_c) do
    MediaTarget.create!(slug: "playlist-c", series_name: "Playlist C", playlist_id: "PL_C")
  end

  let(:targets_scope) { MediaTarget.where(id: [target_a.id, target_b.id, target_c.id]).order(:id) }

  before do
    allow(described_class).to receive(:state_file).and_return(state_file)
    allow(described_class).to receive(:default_targets_scope).and_return(targets_scope)
    described_class.reset_state!
  end

  after do
    FileUtils.rm_rf(temp_dir)
  end

  describe "round-robin playlist rotation with intra-playlist FIFO" do
    it "rotates across playlists and treats empty playlists as NOOPs" do
      # Target A has 2 videos (old and new)
      a_video1 = MediaAsset.create!(
        media_target: target_a,
        filename: "a1.mp4",
        status: :enriched,
        recorded_at: 3.days.ago,
        created_at: 3.days.ago
      )
      a_video2 = MediaAsset.create!(
        media_target: target_a,
        filename: "a2.mp4",
        status: :enriched,
        recorded_at: 1.day.ago,
        created_at: 1.day.ago
      )

      # Target B has 1 video
      b_video1 = MediaAsset.create!(
        media_target: target_b,
        filename: "b1.mp4",
        status: :enriched,
        recorded_at: 2.days.ago,
        created_at: 2.days.ago
      )

      # Target C has no videos initially

      # 1. First selection starts at Target A -> selects A's oldest video (a_video1)
      candidate1 = described_class.next_candidate!(targets_scope: targets_scope)
      expect(candidate1).to eq(a_video1)
      expect(described_class.last_dispatched_target_id).to eq(target_a.id)

      # Simulate A1 being published
      a_video1.update!(status: :processed)

      # 2. Next selection advances to Target B -> selects B's video (b_video1)
      candidate2 = described_class.next_candidate!(targets_scope: targets_scope)
      expect(candidate2).to eq(b_video1)
      expect(described_class.last_dispatched_target_id).to eq(target_b.id)

      # Simulate B1 being published
      b_video1.update!(status: :processed)

      # 3. Next selection advances past B -> Target C has NO videos (NOOP) -> wraps to Target A
      # Target A still has a_video2 -> selects a_video2 in FIFO order
      candidate3 = described_class.next_candidate!(targets_scope: targets_scope)
      expect(candidate3).to eq(a_video2)
      expect(described_class.last_dispatched_target_id).to eq(target_a.id)

      # Simulate A2 being published
      a_video2.update!(status: :processed)

      # 4. Next selection: B has no videos (NOOP), C has no videos (NOOP), A has no videos (NOOP) -> returns nil
      candidate4 = described_class.next_candidate!(targets_scope: targets_scope)
      expect(candidate4).to be_nil

      # 5. Now Target C receives a video
      c_video1 = MediaAsset.create!(
        media_target: target_c,
        filename: "c1.mp4",
        status: :enriched,
        recorded_at: Time.current,
        created_at: Time.current
      )

      # Pointer was at Target A -> advances past A: B NOOP -> Target C wins!
      candidate5 = described_class.next_candidate!(targets_scope: targets_scope)
      expect(candidate5).to eq(c_video1)
      expect(described_class.last_dispatched_target_id).to eq(target_c.id)

      # 6. Verify that recent_evaluations recorded the full sequence including NOOPs
      history = described_class.recent_evaluations
      expect(history.any? { |e| e["target_slug"] == "playlist-b" && e["outcome"] == "noop" }).to be true
      expect(history.any? { |e| e["target_slug"] == "playlist-c" && e["outcome"] == "noop" }).to be true
      expect(history.any? { |e| e["target_slug"] == "playlist-c" && e["outcome"] == "selected" }).to be true

      # 7. Status payload includes panoramic verification report
      payload = described_class.status_payload
      expect(payload["panoramic_verification"]["status"]).to eq("verified")
      expect(payload["panoramic_verification"]["assertions"].all? { |a| a["passed"] }).to be true
    end

    it "peeks without advancing the pointer or writing state" do
      video = MediaAsset.create!(media_target: target_a, filename: "a.mp4", status: :enriched)

      expect(described_class.peek_candidate(targets_scope: targets_scope)).to eq(video)
      expect(File.exist?(state_file)).to be false
    end

    it "initializes from the most recently processed asset when state file is absent" do
      MediaAsset.create!(
        media_target: target_a,
        filename: "old_processed.mp4",
        status: :processed,
        updated_at: 10.minutes.ago
      )
      b_video = MediaAsset.create!(media_target: target_b, filename: "b.mp4", status: :enriched)

      # Fallback resolves last_target_id as target_a.id -> next selection picks target_b!
      expect(described_class.last_dispatched_target_id).to eq(target_a.id)
      expect(described_class.next_candidate!(targets_scope: targets_scope)).to eq(b_video)
    end
  end
end
