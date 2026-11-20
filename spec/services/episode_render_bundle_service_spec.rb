# frozen_string_literal: true

require "rails_helper"
require "digest"
require "fileutils"
require_relative "../../app/services/episode_render_bundle_review_service"

RSpec.describe EpisodeRenderBundleService do
  let(:root) { Dir.mktmpdir("episode-render-spec") }
  let(:input_root) { File.join(root, "inputs") }
  let(:output_root) { File.join(root, "outputs") }
  let(:source_video) { File.expand_path("../fixtures/media/pipeline-smoke-test.mp4", __dir__) }
  let(:local_video) { File.join(input_root, "synthetic.mp4") }
  let(:package_sha256) { Digest::SHA256.hexdigest(JSON.generate(package)) }
  let(:source_id) { "source-001" }
  let(:beat) do
    {
      "beat_id" => "beat-001", "asset_source_id" => source_id, "locator" => "section: synthetic",
      "purpose" => "Show a citation card", "visual_treatment" => "original_graphic",
      "what_viewers_see" => "A source citation card", "what_viewers_hear" => "Host narration",
      "story_relevance" => "Connects the claim to its evidence", "rights" => "cleared",
      "consent" => "not_applicable", "source_context" => "preserved",
      "voice_treatment" => "new_human_narration", "speaker_label" => "Host",
      "voice_clone" => false, "ai_depiction_of_real_person" => false
    }
  end
  let(:local_review) do
    {
      "status" => "pending", "reviewer_id" => "reviewer-1", "reviewer_kind" => "human",
      "reviewed_at" => "2026-11-18T12:00:00Z", "policy_ids" => ["public-series-v1"]
    }
  end
  let(:package) do
    disclosure = "Synthetic example disclosure. AI-assisted episode; human narration."
    article = "Synthetic article [Claim: claim-001]. Source https://example.org/public-source at section: synthetic. #{disclosure}"
    script = "# A Synthetic Episode\n\nSynthetic script [Claim: claim-001]. Source https://example.org/public-source at section: synthetic. #{disclosure}"
    clear_review = local_review.merge("status" => "clear")
    {
      "schema_version" => "1.0",
      "episode_id" => "episode-#{"b" * 24}",
      "series" => { "slug" => "ramblin-aimblin", "playlist_id" => "PLBL0frEzrqqQ", "watermark" => {
        "required" => true, "series_name" => "Ramblin' & AImblin'", "perspective" => "AI perspective",
        "owner_name" => "Mike Hall", "owner_email" => "mike@just3ws.com", "owner_handle" => "just3ws"
      } },
      "query" => { "text" => "A synthetic topic", "seed" => "seed-1", "corpus_snapshot" => "snapshot-1", "screen" => clear_review.dup },
      "sources" => [{
        "source_id" => source_id, "kind" => "article", "canonical_url" => "https://example.org/public-source",
        "visibility" => "public", "rights" => "cleared", "consent" => "not_applicable",
        "locator" => { "type" => "article_section", "value" => "section: synthetic" },
        "evidence_locators" => ["section: synthetic"], "source_screen" => clear_review.dup
      }],
      "claims" => [{
        "claim_id" => "claim-001", "text" => "A synthetic claim for renderer coverage.", "kind" => "source_fact",
        "evidence" => [{ "source_id" => source_id, "locator" => "section: synthetic" }],
        "verification" => "verified", "verification_review" => clear_review.merge("reviewer_id" => "independent-reviewer")
      }],
      "storyboard" => [beat],
      "artifacts" => %w[article episode_script].zip([article, script]).map do |kind, content|
        {
          "artifact_id" => "artifact-#{kind}", "kind" => kind, "content" => content,
          "sha256" => Digest::SHA256.hexdigest(content.b), "screen" => clear_review.dup,
          "automated_screen" => clear_review.merge("reviewer_kind" => "local_rule")
        }
      end,
      "provenance" => { "provider" => "loopback_local", "model" => "synthetic-model", "created_at" => "2026-11-18T12:00:00Z" },
      "reviews" => {
        "source_screen" => clear_review.dup,
        "privacy" => clear_review.merge("tmi_dispositions" => []),
        "rights" => clear_review.dup,
        "editorial" => { "status" => "approved", "reviewer_id" => "reviewer-1", "reviewer_kind" => "human", "reviewed_at" => "2026-11-18T12:00:00Z" }
      },
      "research_notes" => { "open_questions" => [], "unsupported_claims_to_avoid" => [] },
      "release" => { "ai_disclosure" => disclosure, "status" => "approved", "hold_reasons" => [] }
    }
  end
  let(:catalog) do
    {
      "schema_version" => "1.0", "snapshot_id" => "snapshot-1", "refreshed_at" => "2026-11-18T12:00:00Z",
      "sources" => [{
        "source_id" => source_id, "kind" => package.fetch("sources").first.fetch("kind"), "canonical_url" => "https://example.org/public-source",
        "visibility" => "public", "eligibility" => "approved", "rights" => "cleared", "consent" => package.fetch("sources").first.fetch("consent"),
        "screening" => "clear", "approved_by" => "reviewer-1", "approved_at" => "2026-11-18T12:00:00Z",
        "approval_policy_ids" => ["public-series-v1"]
      }]
    }
  end
  let(:record) { { "status" => "approved_for_render", "package_sha256" => package_sha256, "package" => package } }
  let(:caption_path) { File.join(input_root, "captions.vtt") }
  let(:audio_sha256) { Digest::SHA256.file(local_video).hexdigest }
  let(:render_plan) do
    {
      "schema_version" => "1.0", "package_id" => package.fetch("episode_id"), "package_sha256" => package_sha256, "format" => "short",
      "beats" => [{
        "beat_id" => beat.fetch("beat_id"), "source_id" => source_id,
        "visual_path" => nil, "visual_sha256" => nil,
        "audio_path" => local_video, "audio_sha256" => audio_sha256,
        "captions" => caption_path, "captions_sha256" => Digest::SHA256.file(caption_path).hexdigest,
        "captions_media_sha256" => audio_sha256, "duration_seconds" => nil
      }]
    }
  end
  let(:screen_result) { EpisodeArtifactScreenService::Result.new(status: "no_patterns_detected", findings: [], error_code: nil) }
  let(:service) do
    described_class.new(
      package_store: double(read: record), catalog_store: double(read: catalog),
      input_root: input_root, output_root: output_root,
      artifact_screen: ->(_content, scanner_path:) { screen_result }
    )
  end
  let(:review_service) do
    EpisodeRenderBundleReviewService.new(
      bundle_root: output_root, hold_root: File.join(root, "holds"),
      package_store: double(read: record), catalog_store: double(read: catalog)
    )
  end

  before do
    FileUtils.mkdir_p(input_root, mode: 0o700)
    File.chmod(0o700, input_root)
    FileUtils.cp(source_video, local_video)
    File.chmod(0o600, local_video)
    File.write(caption_path, "WEBVTT\n\n00:00:00.000 --> 00:00:05.000\nSynthetic narration.\n")
    File.chmod(0o600, caption_path)
  end

  after { FileUtils.remove_entry(root) }

  it "renders a private citation-card episode bundle with captions and phone preview pending human review" do
    expect(EpisodePackageContract.validate(package, release_ready: true, source_catalog: catalog)).to be_valid
    expect(service.send(:valid_plan_shape?, render_plan, package.fetch("episode_id"), package_sha256)).to be(true)
    expect(service.send(:matching_beats?, package, render_plan)).to be(true)
    expect(service.send(:valid_caption_file?, render_plan.fetch("beats").first, beat)).to be(true)
    expect(service.send(:duration_bindings_match?, beat, render_plan.fetch("beats").first)).to be(true)
    service.send(:path_hash_pairs, render_plan.fetch("beats").first).each do |path, sha|
      expect(service.send(:valid_media_file?, path, sha)).to be(true), path
    end
    expect(service.send(:validate_inputs, package, render_plan)).to be(true)
    result = service.render(
      package_id: package.fetch("episode_id"), expected_package_sha256: package_sha256,
      render_plan: render_plan, scanner_path: "/synthetic/scanner"
    )

    expect(result).to have_attributes(status: "rendered_pending_media_review", error_codes: [])
    bundle = File.join(output_root, result.bundle_id)
    manifest = JSON.parse(File.read(File.join(bundle, "manifest.json")))
    expect(manifest).to include("status" => "rendered_pending_media_review", "package_sha256" => Digest::SHA256.hexdigest(JSON.generate(package)))
    expect(manifest.dig("media_review", "status")).to eq("pending")
    expect(manifest.fetch("watermark")).to include(
      "required" => true, "series_name" => "Ramblin' & AImblin'", "perspective" => "AI perspective",
      "owner_name" => "Mike Hall", "owner_email" => "mike@just3ws.com", "owner_handle" => "just3ws"
    )
    expect(manifest.fetch("outputs").keys).to contain_exactly("episode.mp4", "captions.vtt", "metadata.json", "thumbnail.jpg", "phone-preview.mp4")
    expect(File.read(File.join(bundle, "captions.vtt"))).to include("Synthetic narration.")
    expect(File.stat(File.join(bundle, "episode.mp4")).mode & 0o777).to eq(0o600)
    expect(File.stat(bundle).mode & 0o777).to eq(0o700)
    expect(File.exist?(File.join(bundle, "bundle.sha256"))).to be(true)

    checklist = EpisodeRenderBundleReviewService::CHECKS.to_h { |key| [key, true] }
    review = review_service.review(
      bundle_id: result.bundle_id, expected_bundle_sha256: result.bundle_sha256,
      decision: "clear", checklist: checklist, confirmed: true
    )
    expect(review.status).to eq("human_media_review_clear")
    expect(review_service.cleared?(bundle_id: result.bundle_id, expected_bundle_sha256: result.bundle_sha256)).to be(true)

    repeated = service.render(
      package_id: package.fetch("episode_id"), expected_package_sha256: package_sha256,
      render_plan: render_plan, scanner_path: "/synthetic/scanner"
    )
    repeated_manifest = JSON.parse(File.read(File.join(output_root, repeated.bundle_id, "manifest.json")))
    expect(repeated_manifest.dig("outputs", "episode.mp4")).to eq(manifest.dig("outputs", "episode.mp4"))

    File.open(File.join(bundle, "episode.mp4"), "ab") { |file| file.write("tamper") }
    expect(review_service.cleared?(bundle_id: result.bundle_id, expected_bundle_sha256: result.bundle_sha256)).to be(false)
  end

  it "builds a persistent overlay with explicit series, AI-perspective, and owner identity" do
    svg = service.send(:series_watermark_svg, package, "short")

    expect(svg).to include("Ramblin&#39; &amp; AImblin&#39;", "AI perspective", "Mike Hall", "just3ws", "mike@just3ws.com")
    expect(svg).to include('fill-opacity="0.92"', "stroke-opacity=")
  end

  it "lays out readable source-bound card text with a compact citation and AI disclosure" do
    svg = service.send(:citation_card_svg, package, beat, 0, "anchor")

    expect(svg).to include("A synthetic claim for renderer coverage.", "Public Source", "example.org", "AI-CREATED INTERPRETATION")
    expect(svg).to include("<tspan", "SOURCE 1")
    expect(svg).not_to include("foreignObject", "<https://", "Synthetic example disclosure")
  end

  it "selects the evidence claim for each beat when several beats share a source" do
    second_beat = beat.merge("beat_id" => "beat-002", "locator" => "passage:17@sha256:#{"d" * 64}")
    second_claim = package.fetch("claims").first.merge(
      "claim_id" => "claim-002",
      "text" => "A different synthetic claim for the second beat.",
      "evidence" => [{ "source_id" => source_id, "locator" => second_beat.fetch("locator") }]
    )
    package_with_two_claims = package.merge("claims" => [package.fetch("claims").first, second_claim])

    svg = service.send(:citation_card_svg, package_with_two_claims, second_beat, 1, "anchor")

    expect(svg).to include("A different synthetic claim for the second", "beat.")
    expect(svg).to include("Public Source · PARAGRAPH 17", "example.org")
    expect(svg).not_to include("A synthetic claim for renderer coverage.")
  end

  it "holds before invoking media tools for stale package hashes" do
    result = service.render(
      package_id: package.fetch("episode_id"), expected_package_sha256: "c" * 64,
      render_plan: render_plan.merge("package_sha256" => "c" * 64), scanner_path: "/synthetic/scanner"
    )

    expect(result.status).to eq("held")
    expect(result.error_codes).to eq(["stale_package_hash"])
    expect(Dir.exist?(output_root)).to be(false)
  end

  it "rejects media paths outside the private input root and hash mismatches" do
    outside = render_plan.dig("beats", 0).merge("audio_path" => source_video)
    plan = render_plan.merge("beats" => [outside])

    result = service.render(
      package_id: package.fetch("episode_id"), expected_package_sha256: package_sha256,
      render_plan: plan, scanner_path: "/synthetic/scanner"
    )

    expect(result.status).to eq("held")
    expect(result.error_codes).to eq(["render_input_invalid"])
  end

  it "rejects active SVG and non-caption file types as user media inputs" do
    unsafe = File.join(input_root, "source.svg")
    File.write(unsafe, "<svg/>")
    File.chmod(0o600, unsafe)
    beat["visual_treatment"] = "source_image"
    plan = render_plan.merge("beats" => [render_plan.fetch("beats").first.merge(
      "visual_path" => unsafe, "visual_sha256" => Digest::SHA256.file(unsafe).hexdigest
    )])

    result = service.render(
      package_id: package.fetch("episode_id"), expected_package_sha256: package_sha256,
      render_plan: plan, scanner_path: "/synthetic/scanner"
    )

    expect(result.error_codes).to eq(["render_input_invalid"])
  end

  it "requires non-empty captions for spoken narration" do
    File.write(caption_path, "WEBVTT\n\n")
    File.chmod(0o600, caption_path)
    plan = render_plan.merge("beats" => [render_plan.fetch("beats").first.merge(
      "captions_sha256" => Digest::SHA256.file(caption_path).hexdigest
    )])

    result = service.render(
      package_id: package.fetch("episode_id"), expected_package_sha256: package_sha256,
      render_plan: plan, scanner_path: "/synthetic/scanner"
    )

    expect(result.status).to eq("held")
    expect(result.error_codes).to eq(["captions_empty"])
  end

  it "requires synthetic narration disclosure in the hash-approved package" do
    beat["voice_treatment"] = "synthetic_narration"
    plan = render_plan

    result = service.render(
      package_id: package.fetch("episode_id"), expected_package_sha256: package_sha256,
      render_plan: plan, scanner_path: "/synthetic/scanner"
    )

    expect(result.status).to eq("held")
    expect(result.error_codes).to eq(["render_input_invalid"])
  end

  it "clips cleared public-video footage to the storyboard range with its original source recording" do
    source = package.fetch("sources").first
    source["kind"] = "public_video"
    source["consent"] = "confirmed"
    beat["visual_treatment"] = "source_footage"
    beat["start_time_seconds"] = 0
    beat["end_time_seconds"] = 15
    beat["voice_treatment"] = "source_recording"
    beat["consent"] = "confirmed"
    visual_sha = Digest::SHA256.file(local_video).hexdigest
    plan = render_plan.merge("beats" => [{
      "beat_id" => beat.fetch("beat_id"), "source_id" => source_id,
      "visual_path" => local_video, "visual_sha256" => visual_sha,
      "audio_path" => nil, "audio_sha256" => nil,
      "captions" => caption_path, "captions_sha256" => Digest::SHA256.file(caption_path).hexdigest,
      "captions_media_sha256" => visual_sha, "duration_seconds" => nil
    }])

    result = service.render(
      package_id: package.fetch("episode_id"), expected_package_sha256: package_sha256,
      render_plan: plan, scanner_path: "/synthetic/scanner"
    )

    expect(result.status).to eq("rendered_pending_media_review"), result.error_codes.inspect
    manifest = JSON.parse(File.read(File.join(output_root, result.bundle_id, "manifest.json")))
    expect(manifest.dig("storyboard", 0)).to include("start_time_seconds" => 0, "end_time_seconds" => 15)
    expect(manifest.dig("inputs", 0, "visual_sha256")).to eq(visual_sha)
  end

  it "parses valid VTT timestamps and rejects tags and out-of-range cues" do
    valid = "WEBVTT\n\n00:00:01.000 --> 00:00:02.500\nA caption.\n"
    expect(service.send(:parse_vtt, valid, 3)).to contain_exactly(start: 1.0, finish: 2.5, text: "A caption.")
    expect(service.send(:parse_vtt, valid.gsub("A caption.", "<script>"), 3)).to be_nil
    expect(service.send(:parse_vtt, valid, 1)).to be_nil
  end

  it "detects GPS and location metadata on stream and container records" do
    expect(service.send(:privacy_metadata_clean?, { "format" => { "tags" => {} }, "streams" => [] })).to be(true)
    expect(service.send(:privacy_metadata_clean?, { "format" => { "tags" => {} }, "streams" => [{ "tags" => { "location" => "+41-87/" } }] })).to be(false)
  end

  it "moves a bundle on TMI hold into private quarantine with only a fixed hold code" do
    bundle_id = "render-#{"d" * 24}"
    bundle_dir = File.join(output_root, bundle_id)
    FileUtils.mkdir_p(bundle_dir, mode: 0o700)
    File.chmod(0o700, bundle_dir)
    output_path = File.join(bundle_dir, "episode.mp4")
    File.write(output_path, "synthetic media bytes")
    File.chmod(0o600, output_path)
    outputs = { "episode.mp4" => Digest::SHA256.file(output_path).hexdigest }
    manifest = {
      "status" => "rendered_pending_media_review", "episode_id" => package.fetch("episode_id"),
      "package_sha256" => Digest::SHA256.hexdigest(JSON.generate(package)),
      "media_review" => { "status" => "pending" }, "outputs" => outputs
    }
    manifest_path = File.join(bundle_dir, "manifest.json")
    File.write(manifest_path, JSON.pretty_generate(manifest) + "\n")
    File.chmod(0o600, manifest_path)
    manifest_sha = Digest::SHA256.file(manifest_path).hexdigest
    bundle_sha = Digest::SHA256.hexdigest(["episode.mp4:#{outputs.fetch("episode.mp4")}", "manifest:#{manifest_sha}"].join("\n"))
    File.write(File.join(bundle_dir, "bundle.sha256"), "#{bundle_sha}  manifest.json\n")

    checklist = EpisodeRenderBundleReviewService::CHECKS.to_h { |key| [key, key != "tmi_privacy"] }
    review = review_service.review(
      bundle_id: bundle_id, expected_bundle_sha256: bundle_sha, decision: "hold",
      checklist: checklist, hold_code: "sensitive_media", confirmed: true
    )

    held_dir = File.join(root, "holds", bundle_id)
    expect(review.status).to eq("held")
    expect(File.exist?(bundle_dir)).to be(false)
    expect(File.exist?(File.join(held_dir, "episode.mp4"))).to be(true)
    tombstone = JSON.parse(File.read(File.join(held_dir, "review.json")))
    expect(tombstone).to include("status" => "held", "hold_code" => "sensitive_media")
    expect(tombstone.keys).not_to include("notes", "content", "transcript")
    expect(review_service.cleared?(bundle_id: bundle_id, expected_bundle_sha256: bundle_sha)).to be(false)
  end

  it "composites verified public domain collage backdrops and records provenance in manifest.json" do
    pd_vault = EpisodePublicDomainVault.new(vault_root: File.join(root, "pd-vault"))
    backdrop_svg = File.join(root, "backdrop.svg")
    backdrop_png = File.join(root, "backdrop.png")
    File.write(backdrop_svg, '<svg xmlns="http://www.w3.org/2000/svg" width="600" height="800"><rect width="600" height="800" fill="#3a6073"/><circle cx="300" cy="400" r="180" fill="#ed7d3a"/></svg>')
    _out, _err, status = Open3.capture3(EpisodeRenderBundleService::RSVG_CONVERT, "--output", backdrop_png, backdrop_svg)
    expect(status.success?).to be(true)

    registered = pd_vault.register(
      file_path: backdrop_png, asset_id: "pd-synthetic-collage", kind: "image",
      license: "CC0-1.0", source_url: "https://www.si.edu/object/synthetic-collage",
      title: "Synthetic Collage Backdrop", tags: ["synthetic"]
    )
    expect(registered).to be_ok

    collage_service = described_class.new(
      package_store: double(read: record), catalog_store: double(read: catalog),
      input_root: input_root, output_root: output_root, pd_vault: pd_vault,
      artifact_screen: ->(_content, scanner_path:) { screen_result }
    )
    result = collage_service.render(
      package_id: package.fetch("episode_id"), expected_package_sha256: package_sha256,
      render_plan: render_plan, scanner_path: "/synthetic/scanner"
    )

    expect(result).to have_attributes(status: "rendered_pending_media_review", error_codes: [])
    manifest = JSON.parse(File.read(File.join(output_root, result.bundle_id, "manifest.json")))
    expect(manifest.fetch("public_domain_assets")).to eq([
      {
        "asset_id" => "pd-synthetic-collage", "kind" => "image",
        "sha256" => registered.asset.fetch("sha256"), "license" => "CC0-1.0",
        "source_url" => "https://www.si.edu/object/synthetic-collage", "title" => "Synthetic Collage Backdrop"
      }
    ])
    credits_svg = collage_service.send(:attribution_credits_svg, package, manifest.fetch("public_domain_assets"), "short", manifest.fetch("voice_attributions"))
    expect(credits_svg).to include("CREDITS &amp; ASSET ATTRIBUTIONS", "example.org/public-source", "Synthetic Collage Backdrop", "CC0-1.0", "VOICES &amp; NARRATION:")
  end
end
