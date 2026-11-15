# frozen_string_literal: true

require "rails_helper"

RSpec.describe PatreonCompanionPostService do
  let(:target) do
    MediaTarget.create!(
      slug: "studio-workbench",
      series_name: "Studio Workbench",
      playlist_id: "PLWorkbench123"
    )
  end

  let(:asset) do
    MediaAsset.create!(
      media_target: target,
      title: "The Ship of Theseus: From Wooden Boat to Space Station",
      filename: "workbench-ship-of-theseus.mp4",
      description: "How 15 years of personal infrastructure evolved from shell scripts into an autonomous media platform.",
      lessons_learned: "Identity lives in domain invariants, not volatile syntax or silicon.",
      video_id: "dQw4w9WgXcQ",
      status: :processed,
      tags: %w[ship-of-theseus architecture rails]
    )
  end

  describe ".generate_post" do
    it "builds a grounded draft with an explicit manual publication handoff" do
      post = described_class.generate_post(asset)

      expect(post["title"]).to eq("[Studio Workbench Note] The Ship of Theseus: From Wooden Boat to Space Station")
      expect(post["video_id"]).to eq("dQw4w9WgXcQ")
      expect(post["video_url"]).to eq("https://youtu.be/dQw4w9WgXcQ")
      expect(post["status"]).to eq("staged")
      expect(post["publication_status"]).to eq("awaiting_manual_publish")
      expect(post["publication_method"]).to eq("manual")
      expect(post["creator_url"]).to eq("https://www.patreon.com/just3ws")
      expect(post["audience"]).to eq("creator_selects")
      expect(post["audience_recommendation"]).to eq("paid_members")
      expect(post).not_to have_key("tier_amount_cents")
      expect(post["body"]).to include(asset.description, asset.lessons_learned)
      expect(post["body"]).not_to include("103 seconds", "5-state Maildir", "Apple Silicon M4")
    end
  end

  describe ".stage_post!" do
    let(:tmp_dir) { Dir.mktmpdir("patreon_stage_test") }

    before do
      stub_const("PatreonCompanionPostService::LOCAL_POSTS_DIR", tmp_dir)
      allow_any_instance_of(described_class).to receive(:publish_bus_notification)
    end

    after do
      FileUtils.rm_rf(tmp_dir)
    end

    it "writes the markdown draft and JSON payload to disk and records an event on the asset" do
      result = described_class.stage_post!(asset)

      expect(result.status).to eq(:staged)
      expect(File).to exist(result.path)

      content = File.read(result.path)
      expect(content).to include("title: \"[Studio Workbench Note] The Ship of Theseus: From Wooden Boat to Space Station\"")
      expect(content).to include("publication_status: awaiting_manual_publish")
      expect(content).to include("audience_recommendation: paid_members")
      expect(content).to include(asset.description)

      payload = JSON.parse(File.read(result.path.sub(/\.md\z/, ".json")))
      expect(payload["publication_status"]).to eq("awaiting_manual_publish")

      expect(asset.media_asset_events.where(event_type: "patreon_post_generated")).to exist
    end

    it "keeps member-oriented drafts local even when the video is public" do
      asset.update!(privacy: "public")

      result = described_class.stage_post!(asset)

      expect(File).to exist(result.path)
      expect(Dir).not_to exist(File.join(tmp_dir, "site_posts"))
    end

    it "skips per-video drafts for Ramblin' & Amblin'" do
      target.update!(slug: "ramblin-amblin", series_name: "Ramblin' & Amblin'")
      asset.update!(privacy: "public")

      result = described_class.stage_post!(asset)

      expect(result).to be_a(PostPublishResult::Skipped)
      expect(Dir.children(tmp_dir)).to be_empty
      expect(asset.media_asset_events.where(event_type: "patreon_post_generated")).not_to exist
    end
  end
end
