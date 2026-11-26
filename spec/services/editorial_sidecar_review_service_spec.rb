# frozen_string_literal: true

require "rails_helper"
require "tmpdir"

RSpec.describe EditorialSidecarReviewService do
  subject(:service) { described_class.new }

  let(:target) { MediaTarget.create!(slug: "chicago-code-camp", series_name: "Chicago Code Camp", playlist_id: "PLTest") }
  let(:captions) { "WEBVTT\n\n00:00:00.000 --> 00:00:01.000\nReviewed captions.\n" }
  let(:grade) { { "overall" => { "score" => "warn" }, "audio" => { "track_count" => 1, "integrated_lufs" => -22.0 } } }
  let(:review) do
    { decision: "publish", recording_quality: "complete", consent_status: "not_applicable", rights_status: "cleared",
      sensitive_content_status: "cleared", metadata_approved: true, rationale: "Producer reviewed the recording." }
  end
  let(:asset) do
    MediaAsset.create!(media_target: target, status: :processing, filename: "clip.mp4", title: "Approved title",
      file_path: "#{@stem}.mp4", content_sha256: Digest::SHA256.hexdigest("reviewed bytes"),
      transcript_vtt: captions, sidecar_data: { "title_review" => { "status" => "approved" } })
  end

  around do |example|
    Dir.mktmpdir do |directory|
      @stem = File.join(directory, "pending", "clip")
      FileUtils.mkdir_p(File.dirname(@stem))
      File.write("#{@stem}.mp4", "reviewed bytes")
      File.write("#{@stem}.metadata.json", "{}")
      File.write("#{@stem}.vtt", captions)
      example.run
    end
  end

  def attest
    token = service.attest(target: target, video_path: asset.file_path, title: asset.title, review: review)
    File.write("#{@stem}.manifest.json", JSON.generate(editorial_review_attestation: token))
  end

  it "clears a passing asset with a verified producer attestation and rechecks media before upload" do
    attest

    expect(service.clear!(asset, auto_grade: grade)).to be true
    expect(asset.reload).to be_editorial_publication_cleared
    expect(described_class.reviewed_media_matches?(asset, asset.file_path)).to be true

    File.write(asset.file_path, "changed bytes")
    expect(described_class.reviewed_media_matches?(asset, asset.file_path)).to be false
  end

  it "reuses signed captions and auto-clears through the enrichment job" do
    attest
    asset.update!(status: :pending, title: nil, transcript_vtt: nil, sidecar_data: {})
    asset.record_event!("hydration_completed")
    job = EnrichMediaAssetJob.new
    allow(job).to receive(:stage_working_file) { asset.reload.file_path }
    allow(job).to receive(:release_working_file)
    allow(VideoMetadataExtractor).to receive(:extract).and_return(duration_seconds: 1)
    allow(VideoAutoGradeService).to receive(:grade).and_return(grade)
    allow(AssetVectorIndexService).to receive(:index_asset!)
    expect(job).not_to receive(:transcribe_audio)

    expect { job.perform(asset.id) }.to have_enqueued_job(PublishDispatchJob)

    expect(asset.reload).to be_enriched
    expect(asset.title).to eq("Approved title")
    expect(asset.transcript_vtt).to eq(captions)
    expect(asset.editorial_review.reviewer).to eq(described_class::REVIEWER)
  end

  it "holds when the grade is missing, is an error, or lacks audio measurements" do
    attest

    expect(service.clear!(asset, auto_grade: {})).to be false
    expect(service.clear!(asset, auto_grade: grade.merge("error" => "probe error"))).to be false
    expect(service.clear!(asset, auto_grade: grade.except("audio"))).to be false
    expect(asset.reload.editorial_review).to be_nil
  end

  it "holds for unsigned or changed companions" do
    File.write("#{@stem}.manifest.json", JSON.generate(editorial_review: review))
    expect(service.clear!(asset, auto_grade: grade)).to be false

    attest
    File.write("#{@stem}.metadata.json", '{"changed":true}')
    expect(service.clear!(asset, auto_grade: grade)).to be false
    expect(asset.reload.editorial_review).to be_nil
  end

  it "preserves an explicit hold even when the attestation and grade pass" do
    attest
    asset.create_editorial_review!(review.merge(decision: "hold_for_edit", reviewer: "local_operator", reviewed_at: Time.current))

    expect(service.clear!(asset, auto_grade: grade)).to be false
    expect(asset.reload.editorial_review.decision).to eq("hold_for_edit")
  end
end
