# frozen_string_literal: true

require "rails_helper"
require "tmpdir"
require_relative "../../app/services/episode_pair_preflight_service"

RSpec.describe EpisodePairPreflightService do
  let(:root) { Dir.mktmpdir("episode-pair-spec") }
  let(:site_root) { File.join(root, "site") }
  let(:store_root) { File.join(root, "records") }
  let(:input) do
    { "package_id" => "episode-#{"a" * 24}", "package_sha256" => "b" * 64,
      "bundle_id" => "render-#{"c" * 24}", "bundle_sha256" => "d" * 64,
      "anchor_video_id" => "anchor12345", "article_url" => "https://www.just3ws.com/ai/example/",
      "short_video_ids" => ["short123456"],
      "related_video_confirmed" => true }
  end
  let(:package) do
    { "release" => { "article_url" => "https://www.just3ws.com/ai/example/", "ai_disclosure" => "AI-assisted." },
      "sources" => [{ "canonical_url" => "https://example.org/source" }] }
  end
  let(:package_store) { instance_double(EpisodePackageDraftStore, read: { "status" => "approved_for_render", "package_sha256" => input["package_sha256"], "package" => package }) }
  let(:catalog_store) { double("catalog_store", read: {}) }
  let(:render_review) { double("render_review", cleared?: true) }
  let(:youtube) { double("youtube") }
  let(:quota) { double("quota", can_afford?: true) }
  let(:service) do
    described_class.new(package_store: package_store, catalog_store: catalog_store, render_review: render_review,
      youtube: youtube, site_root: site_root, store_root: store_root, quota: quota)
  end

  before do
    article_dir = File.join(site_root, "ai/example")
    FileUtils.mkdir_p(article_dir)
    File.write(File.join(article_dir, "index.html"), <<~HTML)
      <a href="https://youtube.com/watch?v=anchor12345">Anchor</a>
      <a href="https://youtube.com/shorts/short123456">Short</a>
      <a href="https://youtube.com/playlist?list=PLBL0frEzrqqQ">Playlist</a>
      <a href="https://example.org/source">Source</a> AI-assisted.
    HTML
    allow(EpisodePackageContract).to receive(:validate).and_return(EpisodePackageContract::Result.new(true, []))
    allow(PipelineConfigService).to receive(:quota_costs).and_return("video_batch_lookup" => 1, "playlist_lookup" => 1)
    allow(youtube).to receive(:get_videos)
  end

  it "holds before remote reads when package hash is stale" do
    allow(package_store).to receive(:read).and_return({ "status" => "approved_for_render", "package_sha256" => "f" * 64, "package" => package })
    result = service.check(input, confirmed: true)
    expect(result.error_codes).to include("package_not_currently_approved")
    expect(youtube).not_to have_received(:get_videos)
  end

  it "does not spend quota unless both lookups are affordable" do
    allow(quota).to receive(:can_afford?).and_return(false)
    result = service.check(input, confirmed: true)
    expect(result.error_codes).to include("quota_unavailable")
    expect(youtube).not_to have_received(:get_videos)
  end

  it "requires explicit confirmation before quota-bearing reads" do
    result = service.check(input)
    expect(result.error_codes).to include("confirmation_required")
    expect(youtube).not_to have_received(:get_videos)
  end

  it "holds when the built article omits the exact Short link" do
    File.write(File.join(site_root, "ai/example/index.html"), "<p>AI-assisted.</p>")
    result = service.check(input, confirmed: true)
    expect(result.error_codes).to include("article_anchor_missing", "article_playlist_missing", "article_source_missing", "article_short_missing")
    expect(youtube).not_to have_received(:get_videos)
  end

  it "clears only after the private remote pair and playlist checks pass" do
    allow(youtube).to receive(:get_videos).and_return([
      { "id" => "anchor12345", "snippet" => { "description" => "https://www.just3ws.com/ai/example/ AI-assisted." }, "status" => { "privacyStatus" => "unlisted" } },
      { "id" => "short123456", "snippet" => { "description" => "AI-assisted." }, "status" => { "privacyStatus" => "private" } }
    ])
    allow(youtube).to receive(:playlist_contains_video?).with("PLBL0frEzrqqQ", "anchor12345").and_return(true)
    result = service.check(input, confirmed: true)
    expect(result).to be_clear
    expect(youtube).to have_received(:get_videos).with(%w[anchor12345 short123456])
  end

  it "holds when the Short Related video confirmation is absent" do
    input["related_video_confirmed"] = false
    allow(youtube).to receive(:get_videos).and_return([
      { "id" => "anchor12345", "snippet" => { "description" => "https://www.just3ws.com/ai/example/ AI-assisted." }, "status" => { "privacyStatus" => "unlisted" } },
      { "id" => "short123456", "snippet" => { "description" => "AI-assisted." }, "status" => { "privacyStatus" => "private" } }
    ])
    allow(youtube).to receive(:playlist_contains_video?).and_return(true)
    result = service.check(input, confirmed: true)
    expect(result.error_codes).to include("short_related_video_attestation_missing")
  end

  it "persists only private, hash-bound review metadata" do
    allow(package_store).to receive(:read).and_return(nil)
    service.check(input, confirmed: true)
    record = Dir[File.join(store_root, "*.json")].fetch(0)
    expect(File.stat(store_root).mode & 0o777).to eq(0o700)
    expect(File.stat(record).mode & 0o777).to eq(0o600)
    expect(JSON.parse(File.read(record))).to include("package_sha256" => input["package_sha256"], "bundle_sha256" => input["bundle_sha256"])
  end
end
