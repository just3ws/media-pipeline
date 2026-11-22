# frozen_string_literal: true

require "rails_helper"

RSpec.describe EpisodeConfig do
  it "resolves canonical storage paths under the repository storage directory" do
    expect(described_class.storage_path(:source_catalog)).to end_with("/storage/episode-source-catalog.json")
    expect(described_class.storage_path(:daily_cycles)).to end_with("/storage/episode-daily-cycles")
    expect(described_class.storage_path(:pair_releases)).to end_with("/storage/episode_pair_releases")
  end

  it "exposes canonical policy identifiers and voice defaults" do
    expect(described_class.policy_id(:source_review)).to eq("ramblin-aimblin-source-review-v1")
    expect(described_class.policy_id(:pipeline_release)).to eq("ramblin-aimblin-pipeline-release-v1")
    expect(described_class::ALLOWED_VOICES).to include("macos:Zoe (Premium)")
  end
end
