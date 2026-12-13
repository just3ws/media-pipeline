# frozen_string_literal: true

require "rails_helper"
require "tmpdir"

RSpec.describe YoutubeEmbeddableBackfillService do
  it "prioritizes Sound Above sequence-manifest episodes before remaining video_assets and respects quota reserve" do
    Dir.mktmpdir do |dir|
      manifest_path = File.join(dir, "sequence-manifest.json")
      assets_path = File.join(dir, "video_assets.yml")

      File.write(manifest_path, {
        episodes: [
          { number: 2, slug: "ep-two" },
          { number: 1, slug: "ep-one" }
        ]
      }.to_json)

      File.write(assets_path, {
        "items" => [
          { "id" => "other-video", "platforms" => [{ "platform" => "youtube", "embed_url" => "https://www.youtube.com/embed/vid_other" }] },
          { "id" => "ep-two", "platforms" => [{ "platform" => "youtube", "embed_url" => "https://www.youtube.com/embed/vid_ep2" }] },
          { "id" => "ep-one", "platforms" => [{ "platform" => "youtube", "embed_url" => "https://www.youtube.com/embed/vid_ep1" }] },
          { "id" => "foreign-video", "platforms" => [{ "platform" => "youtube", "embed_url" => "https://www.youtube.com/embed/vid_foreign" }] }
        ]
      }.to_yaml)

      client = instance_double(YoutubeClient)
      allow(client).to receive(:get_channel_info).and_return({ "id" => "UC_MINE" })
      allow(client).to receive(:get_videos).and_return([
        { "id" => "vid_other", "snippet" => { "channelId" => "UC_MINE" }, "status" => { "embeddable" => false } },
        { "id" => "vid_ep2", "snippet" => { "channelId" => "UC_MINE" }, "status" => { "embeddable" => false } },
        { "id" => "vid_ep1", "snippet" => { "channelId" => "UC_MINE" }, "status" => { "embeddable" => false } },
        { "id" => "vid_foreign", "snippet" => { "channelId" => "UC_OTHER" }, "status" => { "embeddable" => false } }
      ])

      allow(YoutubeQuotaService).to receive(:remaining_units).and_return(5000)

      updated_order = []
      expect(client).to receive(:update_video).exactly(3).times do |id, payload|
        updated_order << id
        expect(payload.dig("status", "embeddable")).to be(true)
        { "id" => id, "status" => { "embeddable" => true } }
      end

      service = described_class.new(
        client: client,
        video_assets_path: assets_path,
        sequence_manifest_path: manifest_path,
        min_quota_reserve: 1000,
        batch_limit: 10
      )

      result = service.call(dry_run: false)
      expect(updated_order).to eq(%w[vid_ep1 vid_ep2 vid_other])
      expect(result).to eq({
        updated: 3,
        errors: 0,
        skipped_quota: false,
        remaining_non_embeddable: 0
      })
    end
  end

  it "skips updates when remaining quota is below reserve" do
    Dir.mktmpdir do |dir|
      manifest_path = File.join(dir, "sequence-manifest.json")
      assets_path = File.join(dir, "video_assets.yml")
      File.write(manifest_path, { episodes: [] }.to_json)
      File.write(assets_path, {
        "items" => [
          { "id" => "a", "platforms" => [{ "platform" => "youtube", "embed_url" => "https://www.youtube.com/embed/vid_a" }] }
        ]
      }.to_yaml)

      client = instance_double(YoutubeClient)
      allow(YoutubeQuotaService).to receive(:remaining_units).and_return(1000)
      expect(client).not_to receive(:update_video)

      service = described_class.new(
        client: client,
        video_assets_path: assets_path,
        sequence_manifest_path: manifest_path,
        min_quota_reserve: 1000,
        batch_limit: 10
      )

      result = service.call(dry_run: false)
      expect(result[:skipped_quota]).to be(true)
      expect(result[:updated]).to eq(0)
    end
  end
end
