# frozen_string_literal: true

require "rails_helper"

RSpec.describe GoogleDriveWorkspaceService do
  let(:target) do
    MediaTarget.create!(
      slug: "ramblin-amblin",
      series_name: "Ramblin' & Amblin'",
      playlist_id: "PLTest123"
    )
  end

  let(:drive_client) do
    instance_double(
      GoogleDriveClient,
      authenticated?: true,
      drive_authorized?: false,
      credentials_source_path: "/tmp/mock_oauth.json"
    )
  end

  describe "#reconcile_filesystem! and #audit" do
    it "creates required lifecycle directories, moves blocked/duplicate/canceled assets to matching folders, and sweeps orphan sidecars" do
      Dir.mktmpdir do |base_dir|
        series_dir = File.join(base_dir, target.slug)
        enriched_dir = File.join(series_dir, "enriched")
        hydrating_dir = File.join(series_dir, "hydrating")
        pending_dir = File.join(series_dir, "pending")
        FileUtils.mkdir_p([enriched_dir, hydrating_dir, pending_dir])

        # 1. A blocked asset physically sitting in enriched/
        blocked_video = File.join(enriched_dir, "held_episode.mp4")
        File.write(blocked_video, "blocked video bytes")
        blocked_vtt = File.join(pending_dir, "held_episode.vtt")
        File.write(blocked_vtt, "WEBVTT\n\n00:00:00.000 --> 00:00:02.000\nHello")

        blocked_asset = MediaAsset.create!(
          media_target: target,
          filename: "held_episode.mp4",
          file_path: blocked_video,
          status: :blocked,
          title: "Held Episode Title",
          error_message: "Editorial review required"
        )

        # 2. A duplicate asset physically marooned in hydrating/
        dup_video = File.join(hydrating_dir, "dup_episode (1).mp4")
        File.write(dup_video, "dup video bytes")
        dup_asset = MediaAsset.create!(
          media_target: target,
          filename: "dup_episode (1).mp4",
          file_path: dup_video,
          status: :duplicate
        )

        # 3. A canceled asset physically marooned in pending/
        canceled_video = File.join(pending_dir, "canceled_episode.mp4")
        File.write(canceled_video, "canceled video bytes")
        canceled_asset = MediaAsset.create!(
          media_target: target,
          filename: "canceled_episode.mp4",
          file_path: canceled_video,
          status: :canceled
        )

        service = described_class.new(base_dir: base_dir, drive_client: drive_client)
        pre_audit = service.audit
        expect(pre_audit[:drift_count]).to eq(3)
        expect(pre_audit[:orphan_sidecars_count]).to eq(1)

        res = service.reconcile_filesystem!
        expect(res[:relocated_assets].size).to eq(3)
        expect(res[:relocated_sidecars].size).to eq(1)

        expect(blocked_asset.reload.file_path).to eq(File.join(series_dir, "blocked", "held_episode.mp4"))
        expect(File.exist?(blocked_asset.file_path)).to be(true)
        expect(File.exist?(File.join(series_dir, "blocked", "held_episode.vtt"))).to be(true)

        expect(dup_asset.reload.file_path).to eq(File.join(series_dir, "duplicates", "dup_episode (1).mp4"))
        expect(File.exist?(dup_asset.file_path)).to be(true)

        expect(canceled_asset.reload.file_path).to eq(File.join(series_dir, "canceled", "canceled_episode.mp4"))
        expect(File.exist?(canceled_asset.file_path)).to be(true)

        post_audit = service.audit
        expect(post_audit[:drift_count]).to eq(0)
        expect(post_audit[:orphan_sidecars_count]).to eq(0)
      end
    end
  end

  describe "#export_companion_cards_and_cockpit!" do
    it "writes mobile .card.md dossiers, channel README.md/index.html cockpit, and NotebookLM series anthology" do
      Dir.mktmpdir do |base_dir|
        blocked_dir = File.join(base_dir, target.slug, "blocked")
        FileUtils.mkdir_p(blocked_dir)
        video_path = File.join(blocked_dir, "ep_craft.mp4")
        File.write(video_path, "video payload")

        asset = MediaAsset.create!(
          media_target: target,
          filename: "ep_craft.mp4",
          file_path: video_path,
          status: :blocked,
          title: "SCMC Craftsmanship Reflections",
          social_copy: "Lessons from Software Craftsmanship McHenry County.",
          lessons_learned: "- Pair programming builds shared context.",
          transcript_text: "We founded Software Craftsmanship McHenry County in late 2009.",
          error_message: "Editorial review required"
        )

        service = described_class.new(base_dir: base_dir, drive_client: drive_client)
        res = service.export_companion_cards_and_cockpit!

        expect(res[:cards_written]).to be >= 1
        card_path = File.join(blocked_dir, "ep_craft.card.md")
        expect(File.exist?(card_path)).to be(true)
        card_text = File.read(card_path)
        expect(card_text).to include("SCMC Craftsmanship Reflections")
        expect(card_text).to include("Lessons from Software Craftsmanship McHenry County.")
        expect(card_text).not_to include("\u2014")

        expect(File.exist?(res[:cockpit_readme])).to be(true)
        expect(File.exist?(res[:cockpit_html])).to be(true)
        expect(File.read(res[:cockpit_html])).to include("Media Pipeline Live Pulse")

        anthology_path = File.join(base_dir, "_notebooklm_corpus", "ramblin-amblin-complete-corpus.md")
        expect(File.exist?(anthology_path)).to be(true)
        expect(File.read(anthology_path)).to include("Episode ##{asset.id}: SCMC Craftsmanship Reflections")
      end
    end
  end

  describe "#poll_command_sheet_mutations!" do
    it "applies title, privacy, evergreen, and review approval updates from the Google Sheet" do
      asset = MediaAsset.create!(
        media_target: target,
        filename: "sheet_test.mp4",
        status: :blocked,
        title: "Old Title",
        privacy: "private",
        error_message: "Editorial review required: confirm recording quality.",
        sidecar_data: { "title_review" => { "status" => "review_required" } }
      )
      allow(SiteSyncService).to receive(:sync_asset!).and_return(true)

      authed_client = instance_double(
        GoogleDriveClient,
        get_spreadsheet_values: [
          [
            asset.id.to_s,
            target.slug,
            asset.filename,
            "Updated Mobile Title",
            "unlisted",
            "true",
            "approve_editorial",
            "blocked",
            "Editorial review required",
            ""
          ]
        ]
      )

      service = described_class.new(base_dir: "/tmp", drive_client: authed_client)
      applied = service.poll_command_sheet_mutations!("sheet_123")

      expect(applied).to include({ asset_id: asset.id, action: "approve_editorial" })
      asset.reload
      expect(asset.title).to eq("Updated Mobile Title")
      expect(asset.privacy).to eq("unlisted")
      expect(asset.evergreen_candidate).to be(true)
      expect(asset.status).to eq("enriched")
      expect(asset.editorial_review&.decision).to eq("publish")
    end
  end
end
