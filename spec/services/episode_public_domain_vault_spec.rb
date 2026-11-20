# frozen_string_literal: true

require "rails_helper"
require "tmpdir"

RSpec.describe EpisodePublicDomainVault do
  around do |example|
    Dir.mktmpdir("episode-pd-vault-") do |root|
      @root = root
      @vault = described_class.new(vault_root: File.join(root, "vault"))
      example.run
    end
  end

  let(:sample_image) do
    path = File.join(@root, "blueprint.png")
    File.binwrite(path, "\x89PNG\r\n\x1a\nfake-png-bytes")
    path
  end

  it "registers a verified CC0/PD asset with mode 0600 and selects it deterministically by tag" do
    result = @vault.register(
      file_path: sample_image,
      asset_id: "loc-chicago-rail-1910",
      kind: "image",
      license: "PD-USGov",
      source_url: "https://www.loc.gov/item/example/",
      title: "Chicago Rail Yard 1910",
      tags: %w[chicago trains architecture]
    )

    expect(result).to be_ok
    expect(result.asset.fetch("license")).to eq("PD-USGov")
    expect(File.stat(result.asset.fetch("path")).mode & 0o077).to eq(0)

    picked = @vault.select_for_beat(kind: "image", query_text: "Chicago train station", seed: "seed-1", beat_index: 0)
    expect(picked.fetch("asset_id")).to eq("loc-chicago-rail-1910")
  end

  it "rejects non-PD licenses and hides tampered files from list" do
    bad = @vault.register(
      file_path: sample_image,
      asset_id: "non-pd-asset",
      kind: "image",
      license: "CC-BY-4.0",
      source_url: "https://example.org/photo",
      title: "Attributed Only"
    )
    expect(bad).not_to be_ok
    expect(bad.error_code).to eq("invalid_license")

    good = @vault.register(
      file_path: sample_image,
      asset_id: "smithsonian-gears",
      kind: "image",
      license: "CC0-1.0",
      source_url: "https://www.si.edu/object/example",
      title: "Mechanical Gears",
      tags: ["gears"]
    )
    expect(@vault.list(kind: "image").length).to eq(1)

    File.binwrite(good.asset.fetch("path"), "tampered-bytes")
    expect(@vault.list(kind: "image")).to be_empty
  end
end
