# frozen_string_literal: true

require "rails_helper"

RSpec.describe SiteVideoMetadataSyncJob, type: :job do
  it "delegates to SiteVideoAssetsImportService with quota-safe defaults" do
    service = instance_double(SiteVideoAssetsImportService)
    allow(SiteVideoAssetsImportService).to receive(:new).and_return(service)
    allow(service).to receive(:call).with(
      dry_run: false,
      push_youtube: true,
      include_recording_details: true,
      batch_limit: nil
    ).and_return(
      db_updated: 2,
      youtube_updated: 10,
      playlists_added: 1,
      remaining_videos: 0,
      quota_stopped: false,
      errors: []
    )

    result = described_class.perform_now
    expect(result[:youtube_updated]).to eq(10)
    expect(result[:remaining_videos]).to eq(0)
  end
end
