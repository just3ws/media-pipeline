# frozen_string_literal: true

require "rails_helper"
require "tmpdir"

RSpec.describe ClipMontageDiscoveryService do
  let(:tmpdir) { Dir.mktmpdir("clip-discovery-spec-") }
  let(:proposals_dir) { File.join(tmpdir, "proposals") }
  let(:ledger_path) { File.join(tmpdir, "discovery_ledger.jsonl") }
  let(:target) do
    MediaTarget.create!(
      slug: "discovery-test-series",
      series_name: "Discovery Test Series",
      playlist_id: "PLDISCOVERY123"
    )
  end
  let!(:asset_one) do
    MediaAsset.create!(
      media_target: target,
      filename: "clip_one.mp4",
      file_path: "/tmp/clip_one.mp4",
      title: "A Small Daily Habit",
      status: :processed,
      privacy: "public",
      video_id: "clip-one",
      duration_seconds: 84.0,
      transcript_vtt: "WEBVTT\n\n00:00:00.000 --> 00:00:25.000\nA small habit helps the day go more smoothly.\n"
    )
  end
  let!(:asset_two) do
    MediaAsset.create!(
      media_target: target,
      filename: "clip_two.mp4",
      file_path: "/tmp/clip_two.mp4",
      title: "Pipeline Origin",
      status: :processed,
      privacy: "public",
      video_id: "clip-two",
      duration_seconds: 60.0,
      transcript_vtt: "WEBVTT\n\n00:00:10.000 --> 00:00:35.000\nBuilt a daily synthesis pipeline.\n"
    )
  end

  after { FileUtils.remove_entry(tmpdir) }

  it "persists validated multi-clip YAML manifests and rejects hallucinated asset IDs or bad ranges" do
    private_asset = asset_one.dup
    private_asset.update!(filename: "private_clip.mp4", privacy: "private", video_id: "private-clip", panoramic_journey_id: nil)
    unpublished_asset = asset_two.dup
    unpublished_asset.update!(filename: "unpublished_clip.mp4", status: :enriched, video_id: nil, panoramic_journey_id: nil)

    fake_response = EpisodeAgyProvider::Response.new(
      content: JSON.generate(
        proposals: [
          {
            title: "The Quiet Routine Behind a Working Pipeline",
            output_slug: "quiet-routine-working-pipeline",
            rationale: "One ordinary habit makes a daily process feel dependable.",
            clips: [
              { asset_id: asset_one.id, start: "00:00.0", end: "00:20.0", label: "Oct 22" },
              { asset_id: asset_two.id, start: "00:10.0", end: "00:30.0", label: "Nov 18" }
            ],
            overlays: [
              { style: "terminal", start: "00:05.0", end: "00:18.0", text: "One small handoff" }
            ]
          },
          {
            title: "Hallucinated Asset",
            output_slug: "bad-asset",
            rationale: "References an asset outside the drawn pool.",
            clips: [
              { asset_id: 999_999, start: "00:00.0", end: "00:30.0" }
            ]
          },
          {
            title: "Private Source",
            output_slug: "private-source",
            clips: [
              { asset_id: private_asset.id, start: "00:00.0", end: "00:20.0" }
            ]
          },
          {
            title: "Unpublished Source",
            output_slug: "unpublished-source",
            clips: [
              { asset_id: unpublished_asset.id, start: "00:10.0", end: "00:30.0" }
            ]
          },
          {
            title: "Too Short",
            output_slug: "too-short",
            rationale: "Under the minimum duration threshold.",
            clips: [
              { asset_id: asset_one.id, start: "00:00.0", end: "00:05.0" }
            ]
          }
        ]
      ),
      provider: "fake",
      model: "fake-model"
    )
    fake_provider = double("Provider", ask: fake_response)
    captured_prompt = nil
    allow(fake_provider).to receive(:ask) do |**arguments|
      captured_prompt = arguments.fetch(:prompt)
      fake_response
    end

    result = described_class.discover(
      target_slug: target.slug,
      seed: "20261121-test",
      proposals_dir: proposals_dir,
      ledger_path: ledger_path,
      provider: fake_provider
    )

    expect(result.accepted_paths.length).to eq(1)
    expect(result.rejected_reasons).to eq(%w[unknown_asset_id unknown_asset_id unknown_asset_id duration_too_short])
    expect(File.file?(result.accepted_paths.first)).to be(true)

    manifest = YAML.safe_load_file(result.accepted_paths.first)
    expect(manifest["title"]).to eq("The Quiet Routine Behind a Working Pipeline")
    expect(manifest["clips"].length).to eq(2)
    expect(manifest["discovery"]["seed"]).to eq("20261121-test")
    prompt_payload = JSON.parse(captured_prompt)
    expect(prompt_payload.fetch("eight_ball_lenses").length).to eq(3)
    expect(prompt_payload.fetch("creative_direction")).to include("ordinary")
    service = described_class.new(provider: fake_provider)
    expect(service.send(:draw_everyday_lenses, "20261121-test")).to eq(prompt_payload.fetch("eight_ball_lenses"))

    ledger_line = JSON.parse(File.readlines(ledger_path).last)
    expect(ledger_line["accepted_slugs"].length).to eq(1)
    expect(ledger_line["rejected_reasons"]).to eq(result.rejected_reasons)
  end
end
