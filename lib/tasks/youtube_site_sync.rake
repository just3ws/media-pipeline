# frozen_string_literal: true

namespace :youtube do
  desc "Dry-run or apply video metadata from just3ws.github.io/_data/video_assets.yml (DRY_RUN=1 default, PUSH_YOUTUBE=0, INCLUDE_RECORDING_DETAILS=0, BATCH_LIMIT=nil)"
  task sync_site_metadata: :environment do
    dry_run = ENV.fetch("DRY_RUN", "1") != "0"
    push_youtube = ENV.fetch("PUSH_YOUTUBE", "0") == "1"
    include_recording_details = ENV.fetch("INCLUDE_RECORDING_DETAILS", "0") == "1"
    batch_limit = ENV["BATCH_LIMIT"]&.to_i
    batch_limit = nil if batch_limit&.<= 0

    result = SiteVideoAssetsImportService.new.call(
      dry_run: dry_run,
      push_youtube: push_youtube,
      include_recording_details: include_recording_details,
      batch_limit: batch_limit
    )

    puts JSON.pretty_generate(result.merge(dry_run: dry_run, push_youtube: push_youtube))
  end
end
