# frozen_string_literal: true

require "rails_helper"
require "tmpdir"

RSpec.describe EpisodeDriveAssetArchiveService do
  around do |example|
    Dir.mktmpdir("episode-drive-archive-") do |root|
      @root = root
      @vault = EpisodePublicDomainVault.new(vault_root: File.join(root, "vault"))
      @archive_root = File.join(root, "drive-assets")
      @service = described_class.new(pd_vault: @vault, archive_root: @archive_root)
      example.run
    end
  end

  it "backs up used PD assets once into Drive files/ and tracks multi-episode provenance" do
    image = File.join(@root, "diagram.png")
    File.binwrite(image, "\x89PNG\r\n\x1a\narchived-collage-bytes")
    registered = @vault.register(
      file_path: image, asset_id: "loc-diagram-01", kind: "image",
      license: "PD-USGov", source_url: "https://www.loc.gov/item/diagram-01/",
      title: "Railroad Diagram", tags: ["trains"]
    )
    pd_asset = registered.asset.slice("asset_id", "kind", "sha256", "license", "source_url", "title")
    public_sources = [{ "url" => "https://www.just3ws.com/post/", "locator" => "passage:1", "rights" => "cleared", "consent" => "not_applicable" }]

    first = @service.archive(
      article_slug: "episode-one-20261120t07", article_url: "https://www.just3ws.com/ai/series/ramblin-aimblin/episode-one-20261120t07/",
      episode_id: "episode-#{"a" * 24}", package_sha256: "b" * 64,
      render_bundle_id: "render-#{"c" * 24}", render_bundle_sha256: "d" * 64,
      public_sources: public_sources, public_domain_assets: [pd_asset]
    )
    archive_file = Dir.glob(File.join(@archive_root, "files", "*")).fetch(0)
    allow(Digest::SHA256).to receive(:file).and_call_original
    timed_out = false
    allow(Digest::SHA256).to receive(:file).with(archive_file).and_wrap_original do |original, path|
      unless timed_out
        timed_out = true
        raise IO::TimeoutError
      end
      original.call(path)
    end
    second = @service.archive(
      article_slug: "episode-two-20261120t14", article_url: "https://www.just3ws.com/ai/series/ramblin-aimblin/episode-two-20261120t14/",
      episode_id: "episode-#{"e" * 24}", package_sha256: "f" * 64,
      render_bundle_id: "render-#{"1" * 24}", render_bundle_sha256: "2" * 64,
      public_sources: public_sources, public_domain_assets: [pd_asset]
    )

    expect(first).to be_archived
    expect(first.archived_assets_count).to eq(1)
    expect(second).to be_archived

    archived_files = Dir.glob(File.join(@archive_root, "files", "*"))
    expect(archived_files.length).to eq(1)
    expect(Digest::SHA256.file(archived_files.first).hexdigest).to eq(pd_asset.fetch("sha256"))

    library = JSON.parse(File.read(File.join(@archive_root, "library.json")))
    entry = library.fetch("assets").values.first
    expect(entry.fetch("used_in_episodes")).to eq(%w[episode-one-20261120t07 episode-two-20261120t14])
    expect(entry.fetch("license")).to eq("PD-USGov")

    ep_manifest = JSON.parse(File.read(first.episode_manifest_path))
    expect(ep_manifest.fetch("public_sources")).to eq(public_sources)
    expect(ep_manifest.fetch("public_domain_assets").first).to include(
      "asset_id" => "loc-diagram-01",
      "archive_file" => "files/loc-diagram-01-#{pd_asset.fetch("sha256")[0, 12]}.png"
    )
  end
end
