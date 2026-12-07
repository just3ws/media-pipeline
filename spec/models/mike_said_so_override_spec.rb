# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Mike said so override", type: :request do
  let(:target) do
    MediaTarget.create!(
      slug: "ramblin-amblin",
      series_name: "Ramblin' & Amblin'",
      playlist_id: "PLNtb969T2-l0",
      editorial_review_required: true
    )
  end
  let(:asset) do
    MediaAsset.create!(
      media_target: target,
      filename: "mike-said-so-test.mp4",
      file_path: "/tmp/mike-said-so-test.mp4",
      status: :blocked,
      error_message: "Editorial review required: confirm recording quality.",
      content_sha256: "abc123",
      title: "Original Title"
    )
  end

  before do
    allow(asset).to receive(:transition_queue_dir!)
    allow(MediaAsset).to receive(:find).with(asset.id.to_s).and_return(asset)
  end

  it "rejects missing confirmation phrase or rationale" do
    expect {
      asset.mike_said_so_override!(confirmation: "nope", rationale: "test")
    }.to raise_error(ArgumentError, /Mike said so/)

    expect {
      asset.mike_said_so_override!(confirmation: "Mike said so", rationale: "  ")
    }.to raise_error(ArgumentError, /rationale/)
  end

  it "records a timestamped hash-bound override and releases the asset to enriched" do
    allow(PublishDispatchJob).to receive(:perform_later)

    result = asset.mike_said_so_override!(
      confirmation: "Mike said so",
      rationale: "Approved for immediate publish",
      operator: "mike@just3ws.com",
      channel: "agent"
    )

    expect(result).to be(true)
    expect(asset.reload.status).to eq("enriched")
    expect(asset.mike_said_so_overridden?).to be(true)
    expect(asset.editorial_publication_cleared?).to be(true)

    ev = asset.latest_mike_said_so_override
    expect(ev.details["overridden_by"]).to eq("mike@just3ws.com")
    expect(ev.details["channel"]).to eq("agent")
    expect(ev.details["overridden_at"]).to be_present
    expect(ev.details["content_sha256"]).to eq("abc123")

    # Modifying title invalidates hash-bound override
    asset.update!(title: "Changed Title")
    expect(asset.mike_said_so_overridden?).to be(false)
  end

  it "handles POST /media_assets/:id/mike_said_so_override" do
    allow(PublishDispatchJob).to receive(:perform_later)

    post mike_said_so_override_media_asset_path(asset), params: {
      confirmation: "Mike said so",
      rationale: "UI release"
    }
    expect(response).to redirect_to(media_asset_path(asset))
    expect(asset.reload.status).to eq("enriched")
  end

  it "supports category-scoped overrides in MediaPublicationGuardService without disabling other guards" do
    allow(PublishDispatchJob).to receive(:perform_later)
    asset.update!(sidecar_data: {
      "auto_grade" => { "overall" => { "score" => "fail", "summary" => "Low audio" } },
      "title_review" => { "status" => "review_required" }
    })

    asset.mike_said_so_override!(
      confirmation: "Mike said so",
      rationale: "Audio is intentionally ambient",
      scope: "technical_quality_failure"
    )

    guard_report = MediaPublicationGuardService.new.call(asset.reload)
    tech = guard_report[:guards].find { |g| g[:key] == "technical_quality_failure" }
    title = guard_report[:guards].find { |g| g[:key] == "title_review" }
    expect(tech[:triggered]).to be(true)
    expect(tech[:bypassed]).to be(true)
    expect(tech[:blocks_publication]).to be(false)
    expect(title[:blocks_publication]).to be(true)
  end
end
