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

  it "holds a clip proposal that has no explicit supported conclusion" do
    proposal = {
      "title" => "A Small Daily Habit",
      "throughline" => "A small choice shapes the next moment.",
      "clips" => [{ "asset_id" => asset_one.id, "start" => "00:00.0", "end" => "00:20.0" }]
    }

    reason = described_class.new.send(:validate_proposal, proposal, { asset_one.id => asset_one })

    expect(reason).to eq("missing_conclusion")
  end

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
            throughline: "A routine makes the work feel dependable.",
            conclusion: "Small repeated care is what keeps this process steady.",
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
            throughline: "A fake clip cannot support this idea.",
            conclusion: "Reject the edit when its evidence is missing.",
            output_slug: "bad-asset",
            rationale: "References an asset outside the drawn pool.",
            clips: [
              { asset_id: 999_999, start: "00:00.0", end: "00:30.0" }
            ]
          },
          {
            title: "Private Source",
            throughline: "This source is not public.",
            conclusion: "Do not use a private clip.",
            output_slug: "private-source",
            clips: [
              { asset_id: private_asset.id, start: "00:00.0", end: "00:20.0" }
            ]
          },
          {
            title: "Unpublished Source",
            throughline: "This source is not published.",
            conclusion: "Do not use an unpublished clip.",
            output_slug: "unpublished-source",
            clips: [
              { asset_id: unpublished_asset.id, start: "00:10.0", end: "00:30.0" }
            ]
          },
          {
            title: "Too Short",
            throughline: "The thought needs more room.",
            conclusion: "Use a complete thought with enough time.",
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
    expect(manifest["throughline"]).to eq("A routine makes the work feel dependable.")
    expect(manifest["conclusion"]).to eq("Small repeated care is what keeps this process steady.")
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

  it "supports concept_flashcard lens discovery with syllabus concept cards and flashcard metadata" do
    syllabus_file = File.join(tmpdir, "syllabus.yml")
    File.write(syllabus_file, YAML.dump(
      "concepts" => [
        {
          "id" => "k:posiwid",
          "label" => "POSIWID",
          "summary" => "Measure emitted system behavior over docs.",
          "cluster_url" => "/concepts/#cluster-paradoxes"
        }
      ]
    ))
    prev_env = ENV["PVL_SYLLABUS_PATH"]
    ENV["PVL_SYLLABUS_PATH"] = syllabus_file

    fake_response = EpisodeAgyProvider::Response.new(
      content: JSON.generate(
        proposals: [
          {
            title: "Why Docs Lie and Runtime Tells the Truth",
            throughline: "When a dashboard says green but drops real work, what rule applies?",
            conclusion: "POSIWID: The Purpose of a System Is What It Does.",
            output_slug: "flashcard-posiwid-truth",
            rationale: "Pairs a crisp production observation directly with POSIWID.",
            flashcard: {
              concept_id: "k:posiwid",
              canonical_term: "POSIWID",
              front_prompt: "Why do docs lie when users still fail?",
              invariant: "Assert emitted boundary closure over static intent.",
              deep_link: "/concepts/#cluster-paradoxes"
            },
            clips: [
              { asset_id: asset_one.id, start: "00:00.0", end: "00:24.0", label: "Example" }
            ],
            overlays: [
              { style: "terminal", start: "00:16.0", end: "00:24.0", text: "POSIWID | Assert emitted closure" }
            ]
          }
        ]
      ),
      provider: "fake",
      model: "fake-model"
    )
    captured_instructions = nil
    captured_prompt = nil
    fake_provider = double("Provider")
    allow(fake_provider).to receive(:ask) do |**args|
      captured_instructions = args.fetch(:instructions)
      captured_prompt = args.fetch(:prompt)
      fake_response
    end

    result = described_class.discover(
      target_slug: target.slug,
      lens: "concept_flashcard",
      seed: "20261226-flashcard",
      proposals_dir: proposals_dir,
      ledger_path: ledger_path,
      provider: fake_provider
    )

    expect(result.accepted_paths.length).to eq(1)
    expect(captured_instructions).to include("Flash Card Concept Shorts")
    prompt_payload = JSON.parse(captured_prompt)
    expect(prompt_payload.fetch("lens")).to eq("concept_flashcard")
    expect(prompt_payload.fetch("concept_cards").first["id"]).to eq("k:posiwid")

    manifest = YAML.safe_load_file(result.accepted_paths.first)
    expect(manifest.dig("discovery", "lens")).to eq("concept_flashcard")
    expect(manifest.dig("flashcard", "concept_id")).to eq("k:posiwid")
    expect(manifest.dig("flashcard", "canonical_term")).to eq("POSIWID")
  ensure
    ENV["PVL_SYLLABUS_PATH"] = prev_env
  end

  it "rejects unsupported discovery lenses" do
    expect do
      described_class.discover(target_slug: target.slug, lens: "unknown", provider: double("Provider"))
    end.to raise_error(ArgumentError, /Unsupported discovery lens/)
  end
end
