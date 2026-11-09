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
    it "constructs a comprehensive companion article explaining Panoramic View and AI augmented development" do
      post = described_class.generate_post(asset)

      expect(post["title"]).to eq("[Workbench Note] The Ship of Theseus: From Wooden Boat to Space Station")
      expect(post["video_id"]).to eq("dQw4w9WgXcQ")
      expect(post["video_url"]).to eq("https://youtu.be/dQw4w9WgXcQ")
      expect(post["tier"]).to eq("Studio Notes")
      expect(post["tier_amount_cents"]).to eq(500)
      expect(post["body"]).to include("The Panoramic View: Safer AI-Assisted Augmented Development")
      expect(post["body"]).to include("Internal Context Mapping")
      expect(post["body"]).to include("External Context Mapping")
      expect(post["body"]).to include("Apple Silicon M4 Metal GPU")
      expect(post["body"]).to include("5-state Maildir queue")
    end
  end

  describe ".stage_post!" do
    let(:tmp_dir) { Dir.mktmpdir("patreon_stage_test") }

    before do
      stub_const("PatreonCompanionPostService::LOCAL_POSTS_DIR", tmp_dir)
      stub_const("PatreonCompanionPostService::SITE_POSTS_DIR", File.join(tmp_dir, "site_posts"))
    end

    after do
      FileUtils.rm_rf(tmp_dir)
    end

    it "writes the markdown draft and JSON payload to disk and records an event on the asset" do
      result = described_class.stage_post!(asset)

      expect(result[:status]).to eq(:staged)
      expect(File).to exist(result[:path])

      content = File.read(result[:path])
      expect(content).to include("title: \"[Workbench Note] The Ship of Theseus: From Wooden Boat to Space Station\"")
      expect(content).to include("The Panoramic View: Safer AI-Assisted Augmented Development")

      expect(asset.media_asset_events.where(event_type: "patreon_post_generated")).to exist
    end
  end
end
