# frozen_string_literal: true

require "rails_helper"
require "tmpdir"

RSpec.describe EpisodeDailyMediaCycleService do
  let(:cycle_key) { "2026-11-19" }
  let(:now) { Time.iso8601("2026-11-19T14:00:00Z") }
  let(:package_id) { "episode-#{"a" * 24}" }
  let(:package_sha256) { "b" * 64 }
  let(:bundle_id) { "render-#{"c" * 24}" }
  let(:bundle_sha256) { "d" * 64 }
  let(:package_record) do
    {
      "package_id" => package_id, "package_sha256" => package_sha256, "status" => "approved_for_render",
      "review" => { "reviewer_kind" => "automated", "policy_id" => EpisodePackageDraftStore::AUTOMATED_RELEASE_POLICY_ID,
        "package_sha256" => package_sha256 },
      "package" => {
        "storyboard" => [{ "beat_id" => "beat-001", "asset_source_id" => "src-public-1" }],
        "artifacts" => [
          { "kind" => "episode_script", "content" => "# A Specific Angle\n[AI NARRATOR, supported point]\nA supported sentence.\n[Claim: claim-001] [EDITOR NOTE, on-screen citation: https://www.just3ws.com/source (paragraph 1)]" },
          { "kind" => "article", "content" => "# A Specific Angle" }
        ]
      }
    }
  end
  let(:narration_result) do
    double(ready?: true, error_codes: [], beats: [{
      "beat_id" => "beat-001", "source_id" => "src-public-1", "audio_path" => "/private/beat-001.wav",
      "audio_sha256" => "e" * 64, "captions_path" => "/private/beat-001.vtt",
      "captions_sha256" => "f" * 64, "duration_seconds" => 35.0
    }])
  end

  around do |example|
    Dir.mktmpdir("episode-media-cycle-") do |root|
      @cycle_store = EpisodeDailyCycleStore.new(storage_root: root)
      example.run
    end
  end

  def ready_cycle
    @cycle_store.claim(cycle_key: cycle_key, trigger: "manual", now: now)
    @cycle_store.advance(cycle_key: cycle_key, status: "researching", now: now + 1.minute)
    @cycle_store.advance(cycle_key: cycle_key, status: "candidate_ready", now: now + 2.minutes,
      evidence: { "research_run_id" => "episode-run-#{"e" * 32}", "draw_id" => "draw-#{"f" * 24}",
        "snapshot_id" => "snapshot-123", "source_ids" => ["src-public-1"], "sha256" => "1" * 64 })
    @cycle_store.advance(cycle_key: cycle_key, status: "packaging", now: now + 3.minutes)
    @cycle_store.advance(cycle_key: cycle_key, status: "package_ready", now: now + 4.minutes,
      evidence: { "research_run_id" => "episode-run-#{"e" * 32}", "package_id" => package_id,
        "sha256" => package_sha256 })
  end

  def service(narration:, renderer:, bundle_review:, reviewer:, handoff:)
    described_class.new(cycle_store: @cycle_store, package_store: double(read: package_record),
      narration: narration, renderer: renderer, bundle_review: bundle_review,
      media_reviewer: reviewer, handoff: handoff)
  end

  it "narrates, renders, automatically reviews, and stages a hash-bound private handoff" do
    ready_cycle
    narration = double(narrate: narration_result)
    renderer = double(render: double(rendered?: true, bundle_id: bundle_id, bundle_sha256: bundle_sha256, error_codes: []))
    bundle_review = double
    reviewer = double(review: double(clear?: true, error_codes: []))
    handoff = double(stage: double(staged?: true, filename: "a-specific-angle-20261119.mp4",
      article_url: "https://www.just3ws.com/ai/series/ramblin-aimblin/a-specific-angle-20261119/", error_codes: []))

    result = service(narration: narration, renderer: renderer, bundle_review: bundle_review,
      reviewer: reviewer, handoff: handoff).run(cycle_key: cycle_key, now: now + 5.minutes)

    expect(result).to have_attributes(status: "staged", bundle_id: bundle_id,
      filename: "a-specific-angle-20261119.mp4")
    expect(narration).to have_received(:narrate).with(hash_including(
      "package_id" => package_id, "package_sha256" => package_sha256,
      "beats" => [hash_including("beat_id" => "beat-001", "lines" => ["A supported sentence."])]
    ))
    expect(renderer).to have_received(:render).with(hash_including(
      package_id: package_id, expected_package_sha256: package_sha256,
      render_plan: hash_including("format" => "short")
    ))
    expect(reviewer).to have_received(:review).with(bundle_id: bundle_id, expected_bundle_sha256: bundle_sha256)
    expect(handoff).to have_received(:stage).with(bundle_id: bundle_id,
      expected_bundle_sha256: bundle_sha256, article_slug: "a-specific-angle-20261119")
    expect(@cycle_store.read(cycle_key).fetch("status")).to eq("staged")
  end

  it "resumes at media review when a rendered bundle is already checkpointed" do
    ready_cycle
    @cycle_store.advance(cycle_key: cycle_key, status: "rendering", now: now + 5.minutes)
    @cycle_store.advance(cycle_key: cycle_key, status: "rendered", now: now + 6.minutes,
      evidence: { "bundle_id" => bundle_id, "sha256" => bundle_sha256 })
    narration = double
    renderer = double
    bundle_review = double(verified_bundle: { "manifest" => {} })
    reviewer = double(review: double(clear?: true, error_codes: []))
    handoff = double(stage: double(staged?: true, filename: "episode.mp4", article_url: "https://www.just3ws.com/ai/series/ramblin-aimblin/a-specific-angle-20261119/", error_codes: []))
    expect(narration).not_to receive(:narrate)
    expect(renderer).not_to receive(:render)

    result = service(narration: narration, renderer: renderer, bundle_review: bundle_review,
      reviewer: reviewer, handoff: handoff).run(cycle_key: cycle_key, now: now + 7.minutes)

    expect(result).to have_attributes(status: "staged", bundle_id: bundle_id)
  end

  it "extracts hook and closing beats alongside claim beats for narration" do
    script = <<~SCRIPT
      # A Specific Angle
      [AI NARRATOR, opening]
      Why did this script break in 2012?
      [Beat: beat-hook]

      [AI NARRATOR, supported point]
      A supported sentence.
      [Claim: claim-001] [EDITOR NOTE, on-screen citation: https://www.just3ws.com/source (paragraph 1)]

      [AI NARRATOR, close]
      Read the full breakdown in the description.
      [Beat: beat-closing]
    SCRIPT
    record_with_hook = package_record.deep_dup
    record_with_hook["package"]["storyboard"] = [
      { "beat_id" => "beat-hook", "asset_source_id" => "src-public-1" },
      { "beat_id" => "beat-001", "asset_source_id" => "src-public-1" },
      { "beat_id" => "beat-closing", "asset_source_id" => "src-public-1" }
    ]
    record_with_hook["package"]["artifacts"][0]["content"] = script

    plan = service(narration: double, renderer: double, bundle_review: double, reviewer: double, handoff: double)
      .send(:narration_plan, record_with_hook)

    expect(plan.fetch("beats").map { |b| [b.fetch("beat_id"), b.fetch("lines")] }).to eq([
      ["beat-hook", ["Why did this script break in 2012?"]],
      ["beat-001", ["A supported sentence."]],
      ["beat-closing", ["Read the full breakdown in the description."]]
    ])
  end
end
