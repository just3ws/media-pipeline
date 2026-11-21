# frozen_string_literal: true

require "rails_helper"
require "tmpdir"

RSpec.describe EpisodePairReleaseService do
  let(:tmpdir) { Dir.mktmpdir("episode-pair-release-") }
  let(:store) { EpisodePairReleaseStore.new(root: File.join(tmpdir, "releases")) }
  let(:article_path) { File.join(tmpdir, "site", "ai", "series", "ramblin-aimblin", "test-episode.md") }
  let(:registry_path) { File.join(tmpdir, "site", "_data", "ramblin_aimblin_episodes.yml") }
  let(:base_input) do
    {
      release_id: "rel-20261121-01",
      target_slug: "ramblin-aimblin",
      policy_id: EpisodeAutomatedPipelineReleasePolicyService::POLICY_ID,
      playlist_id: "PLBL0frEzrqqQ",
      package_sha256: "a" * 64,
      render_bundle_sha256: "b" * 64,
      video_id: "l6wwVG1d9SM",
      article_path: article_path,
      article_content: "---\ntitle: Test\n---\nPaired article body.\n",
      registry_path: registry_path,
      registry_content: "- slug: test-episode\n  status: public\n"
    }
  end

  before do
    FileUtils.mkdir_p(File.dirname(registry_path))
    File.write(registry_path, "# original registry\n[]\n")
  end

  after { FileUtils.remove_entry(tmpdir) }

  it "completes a paired release, persists exact hashes, and is idempotent on replay" do
    client = double("YoutubeClient")
    expect(client).to receive(:update_video_privacy).with("l6wwVG1d9SM", "public").once
    verifier = ->(_req) { true }

    service = described_class.new(store: store, youtube_client: client, verifier: verifier)
    result = service.execute(base_input)

    expect(result.state).to eq("released")
    expect(result.rolled_back).to be(false)
    expect(File.read(article_path)).to include("Paired article body.")
    expect(File.read(registry_path)).to include("test-episode")

    replay = service.execute(base_input)
    expect(replay.state).to eq("released")
    expect(replay.reason_code).to eq("already_released")
  end

  it "rolls back the article and registry if YouTube promotion fails" do
    client = double("YoutubeClient")
    allow(client).to receive(:update_video_privacy).with("l6wwVG1d9SM", "public").and_raise(StandardError, "youtube_quota_exceeded")

    service = described_class.new(store: store, youtube_client: client)
    result = service.execute(base_input)

    expect(result.state).to eq("rolled_back")
    expect(result.rolled_back).to be(true)
    expect(result.reason_code).to eq("youtube_quota_exceeded")
    expect(File.exist?(article_path)).to be(false)
    expect(File.read(registry_path)).to eq("# original registry\n[]\n")
  end

  it "rolls back both the article/registry and reverts YouTube to private if post-publish verification fails" do
    client = double("YoutubeClient")
    expect(client).to receive(:update_video_privacy).with("l6wwVG1d9SM", "public").ordered
    expect(client).to receive(:update_video_privacy).with("l6wwVG1d9SM", "private").ordered
    verifier = ->(_req) { false }

    service = described_class.new(store: store, youtube_client: client, verifier: verifier)
    result = service.execute(base_input)

    expect(result.state).to eq("rolled_back")
    expect(result.rolled_back).to be(true)
    expect(result.reason_code).to eq("pair_verification_failed")
    expect(File.exist?(article_path)).to be(false)
    expect(File.read(registry_path)).to eq("# original registry\n[]\n")
  end

  it "rejects non-ramblin-aimblin targets or mismatched policy IDs fail-closed" do
    client = double("YoutubeClient")
    expect(client).not_to receive(:update_video_privacy)

    service = described_class.new(store: store, youtube_client: client)
    wrong_target = service.execute(base_input.merge(target_slug: "ramblin-amblin"))
    expect(wrong_target.state).to eq("rejected")
    expect(wrong_target.reason_code).to eq("target_not_authorized")

    wrong_policy = service.execute(base_input.merge(policy_id: "other-policy"))
    expect(wrong_policy.state).to eq("rejected")
    expect(wrong_policy.reason_code).to eq("policy_mismatch")
  end
end
