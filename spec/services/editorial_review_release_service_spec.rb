# frozen_string_literal: true

require "rails_helper"
require "tmpdir"

RSpec.describe EditorialReviewReleaseService do
  subject(:service) { described_class.new }

  let(:target) { MediaTarget.create!(slug: "phalanx-duel", series_name: "Phalanx Duel", playlist_id: "PLTest", editorial_review_required: false) }
  let(:asset) do
    MediaAsset.create!(media_target: target, filename: "episode.mp4", file_path: @source,
      status: :blocked, error_message: "Editorial review required before publication.",
      editorial_review_required: false, content_sha256: Digest::SHA256.file(@source).hexdigest,
      title: "Reviewed title", sidecar_data: { "title_review" => { "status" => "approved" } },
      transcript_text: "Available transcript", transcript_vtt: "WEBVTT\n")
  end
  let(:approval) do
    { decision: "publish", recording_quality: "complete", consent_status: "confirmed", rights_status: "cleared",
      sensitive_content_status: "cleared", metadata_approved: true, rationale: "Reviewed the recording and permissions." }
  end

  around do |example|
    Dir.mktmpdir do |root|
      @directory = File.realpath(root)
      @source = File.join(@directory, "phalanx-duel", "blocked", "episode.mp4")
      @destination = File.join(@directory, "phalanx-duel", "enriched", "episode.mp4")
      FileUtils.mkdir_p(File.dirname(@source))
      File.write(@source, "video bytes")
      example.run
    end
  end

  before do
    allow(PipelineConfigService).to receive(:unique_intake_roots).and_return([@directory])
    allow(PublishDispatchJob).to receive(:perform_later)
  end

  it "preserves missing and explicit negative reviews on targets with review disabled" do
    expect(asset).not_to be_editorial_publication_cleared
    expect(service.inspect_asset(asset, batch: true)[:release_blocker]).to eq("editorial_review_missing")

    asset.create_editorial_review!(approval.merge(decision: "hold_for_edit", reviewer: "local_operator", reviewed_at: Time.current))
    expect(asset).not_to be_editorial_publication_cleared
    expect { service.release!(asset, batch: true) }.to raise_error(described_class::Held, "editorial_review_incomplete")
    expect(File).to exist(@source)
  end

  it "retains a stored per-asset review requirement when a technical failure is active" do
    asset.update!(status: :failed, error_message: "Audio extraction failed", editorial_review_required: true)

    expect(asset).to be_editorial_review_required
    expect(asset).not_to be_editorial_publication_cleared
  end

  it "accepts an audited Phalanx Duel exception for the exact recording and title" do
    2.times { asset.waive_editorial_review!(rationale: "The operator relaxed the Phalanx Duel editorial gate.") }

    expect(asset.reload).to be_editorial_publication_cleared
    expect(service.inspect_asset(asset, batch: true)).to include(editorial_decision: "policy_waived", release_blocker: nil)
    expect(asset.media_asset_events.where(event_type: "editorial_review_waived").count).to eq(1)
    expect(asset).to be_blocked
    expect(PublishDispatchJob).not_to have_received(:perform_later)

    asset.update!(title: "Changed title")
    expect(asset).not_to be_editorial_publication_cleared

    asset.update!(title: "Reviewed title")
    service.release!(asset, batch: true)
    expect(asset.reload).to be_enriched

    asset.update!(title: "Changed title after release")
    expect(asset).not_to be_editorial_publication_cleared
  end

  it "records an explicit manual review, moves companions, and releases a valid hold" do
    File.write(@source.sub(/mp4\z/, "vtt"), "WEBVTT\n")
    File.write("#{@source}.blocked.json", "{}")

    service.release!(asset, review_attributes: approval)

    expect(asset.reload).to be_enriched
    expect(asset.file_path).to eq(@destination)
    expect(asset.editorial_review).to be_publication_cleared
    expect(File).to exist(@destination.sub(/mp4\z/, "vtt"))
    expect(File).not_to exist("#{@source}.blocked.json")
    expect(asset.media_asset_events.pluck(:event_type)).to include("editorial_review_completed", "editorial_hold_released")
    expect(PublishDispatchJob).to have_received(:perform_later).once
  end

  it "completes a retry after the master moved and the database still records the hold" do
    asset.create_editorial_review!(approval.merge(reviewer: "local_operator", reviewed_at: Time.current))
    FileUtils.mkdir_p(File.dirname(@destination))
    File.rename(@source, @destination)

    service.release!(asset, batch: true)

    expect(asset.reload.file_path).to eq(@destination)
    expect(asset).to be_enriched
  end

  it "keeps a filesystem conflict blocked and rolls back a new review" do
    asset
    FileUtils.mkdir_p(File.dirname(@destination))
    File.write(@destination, "unrelated media")

    expect { service.release!(asset, review_attributes: approval) }.to raise_error(described_class::Held, "destination_master_conflict")
    expect(asset.reload).to be_blocked
    expect(asset.editorial_review).to be_nil
    expect(File).to exist(@source)
    expect(PublishDispatchJob).not_to have_received(:perform_later)
  end
end
