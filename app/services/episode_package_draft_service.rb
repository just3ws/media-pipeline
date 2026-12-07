# frozen_string_literal: true

require "digest"
require "json"
require "securerandom"
require "time"
require_relative "episode_research_run_store"
require_relative "pipeline_config_service"
require_relative "episode_source_catalog_store"
require_relative "episode_source_content_service"
require_relative "episode_artifact_screen_service"
require_relative "episode_package_contract"
require_relative "episode_package_draft_store"
require_relative "episode_writing_provider"

class EpisodePackageDraftService
  AI_DISCLOSURE = "Ramblin' & AImblin' is an AI-assembled perspective drawn from Mike Hall's public writing and talks via the AI 8-Ball serendipity draw. Narrated by an AI co-host (Zoe) and an authorized synthetic model of Mike Hall's voice. Claims from Mike's own work reflect his stated perspective; open or speculative claims note what would verify them."
  POLICY_IDS = %w[episode-package-candidate-v1 public-surface-pattern-scan-v1 tmi-audience-review-v1].freeze

  Result = Data.define(:status, :package_id, :error_code, :finding_codes) do
    def created? = status == "draft_requires_human_review"
  end

  def initialize(
    run_store: EpisodeResearchRunStore.new,
    catalog_store: EpisodeSourceCatalogStore,
    content_service: EpisodeSourceContentService.new,
    draft_store: EpisodePackageDraftStore.new,
    scanner: EpisodeArtifactScreenService,
    clock: -> { Time.now.utc },
    writing_provider: EpisodeWritingProvider
  )
    @run_store = run_store
    @catalog_store = catalog_store
    @content_service = content_service
    @draft_store = draft_store
    @scanner = scanner
    @clock = clock
    @writing_provider = writing_provider
  end

  def build(run_id:, scanner_path: PipelineConfigService.public_surface_scanner_path)
    run = @run_store.read(run_id)
    return held("research_candidate_unavailable") unless run
    return held("fact_check_selection_required") unless run.dig("review", "status") == "selected_for_fact_check"
    return held("research_candidate_incomplete") unless valid_research_candidate?(run)

    catalog = @catalog_store.read
    return held("source_catalog_unavailable") unless catalog
    return held("catalog_snapshot_changed") unless catalog["snapshot_id"] == run["catalog_snapshot_id"]

    model_inputs = run.fetch("selected_source_ids").map do |source_id|
      @content_service.model_input_record(
        source_id: source_id, catalog: catalog,
        automation_policy_id: run["source_review_policy_id"]
      )
    end
    return held("source_content_review_required") if model_inputs.any?(&:nil?)
    prepared_ids = model_inputs.map { |item| item.dig("source", "source_id") }
    return held("source_content_identity_mismatch") unless prepared_ids == run.fetch("selected_source_ids")

    current_catalog = @catalog_store.read
    return held("catalog_snapshot_changed") unless current_catalog && current_catalog["snapshot_id"] == catalog["snapshot_id"]

    screening = @scanner.screen(JSON.generate("question" => run["question"], "research_draft" => run["draft"]),
      scanner_path: scanner_path)
    return screening_hold(screening, "research_input_screen_required") unless screening.status == "no_patterns_detected"

    episode_package = candidate_package(run: run, source_inputs: model_inputs, catalog: catalog, scanner_path: scanner_path)
    return episode_package if episode_package.is_a?(Result)

    validation = EpisodePackageContract.validate(episode_package)
    return held("episode_package_contract_failed", finding_codes: validation.error_codes) unless validation.valid?
    return held("episode_package_store_failed") unless @draft_store.write(episode_package)

    Result.new(status: "draft_requires_human_review", package_id: episode_package.fetch("episode_id"),
      error_code: nil, finding_codes: [].freeze)
  rescue StandardError
    held("episode_package_draft_failed")
  end

  private

  def valid_research_candidate?(run)
    run["question"].is_a?(String) && run["draft"].is_a?(Hash) &&
      run["draft"]["episode_angles"].is_a?(Array) && run["draft"]["episode_angles"].any? &&
      run["draft"]["supported_points"].is_a?(Array) && run["draft"]["supported_points"].any?
  end

  def candidate_package(run:, source_inputs:, catalog:, scanner_path:)
    source_map = source_inputs.to_h { |item| [item.dig("source", "source_id"), item] }
    angle = run.fetch("draft").fetch("episode_angles").first
    points = run.fetch("draft").fetch("supported_points")
    claims = build_claims(points, source_map)
    return held("research_evidence_locator_invalid") unless claims

    created_at = @clock.call.utc.iso8601
    package_id = "episode-#{SecureRandom.hex(12)}"
    disclosure = AI_DISCLOSURE
    writing_options = {
      question: run.fetch("question"), angle: angle, claims: claims, source_inputs: source_inputs,
      source_catalog: catalog, scanner_path: scanner_path
    }
    writing_options[:automation_policy_id] = run["source_review_policy_id"] if run["source_review_policy_id"]
    writing = @writing_provider.write(**writing_options)
    return held(writing.error_code || "episode_writing_held", finding_codes: writing.finding_codes) unless writing.ready?

    article = article_content(angle, claims, source_map, run, disclosure, writing.draft)
    script = script_content(angle, claims, source_map, run, disclosure, writing.draft)
    article_screen = screened_artifact(article, scanner_path, created_at)
    return article_screen if article_screen.is_a?(Result)
    script_screen = screened_artifact(script, scanner_path, created_at)
    return script_screen if script_screen.is_a?(Result)

    sources = source_inputs.map { |item| package_source(item) }
    primary_evidence = claims.first.fetch("evidence").first
    primary_source = source_map.fetch(primary_evidence.fetch("source_id")).fetch("source")
    hook_beat = {
      "beat_id" => "beat-hook",
      "asset_source_id" => primary_source.fetch("source_id"),
      "locator" => primary_evidence.fetch("locator"),
      "purpose" => "Open with a 0-to-2-second hook framing the episode question.",
      "visual_treatment" => "original_graphic",
      "what_viewers_see" => "An original animated hook citation card presents the episode title and framing tension.",
      "what_viewers_hear" => "Zoe (AI co-host) delivers the opening hook alongside Mike's authorized synthetic voice.",
      "story_relevance" => "Establishes the episode question immediately with direct attribution to Mike's public archive.",
      "rights" => primary_source.fetch("rights"),
      "consent" => primary_source.fetch("consent"),
      "source_context" => "needs_review",
      "voice_treatment" => "synthetic_narration",
      "speaker_label" => "Zoe (AI co-host, distinct synthetic voice)",
      "voice_clone" => false,
      "ai_depiction_of_real_person" => false
    }
    claim_beats = claims.each_with_index.map do |claim, idx|
      evidence = claim.fetch("evidence").first
      source = source_map.fetch(evidence.fetch("source_id")).fetch("source")
      mike_beat = idx.even?
      {
        "beat_id" => "beat-#{claim.fetch("claim_id").delete_prefix("claim-")}",
        "asset_source_id" => source.fetch("source_id"),
        "locator" => evidence.fetch("locator"),
        "purpose" => "Explore Mike's perspective and ground this claim in its reviewed public source.",
        "visual_treatment" => "original_graphic",
        "what_viewers_see" => "An original animated citation card shows the claim ID, source URL, passage locator, and verification path.",
        "what_viewers_hear" => mike_beat ?
          "Mike Hall's authorized synthetic voice delivers #{claim.fetch("claim_id")}." :
          "Zoe (AI co-host) responds to #{claim.fetch("claim_id")} and notes what would verify open claims.",
        "story_relevance" => "Connects the episode question to Mike's stated perspective and cited passage.",
        "rights" => source.fetch("rights"),
        "consent" => source.fetch("consent"),
        "source_context" => "needs_review",
        "voice_treatment" => "synthetic_narration",
        "speaker_label" => mike_beat ?
          "Mike Hall (authorized synthetic voice)" :
          "Zoe (AI co-host, distinct synthetic voice)",
        "voice_clone" => mike_beat,
        "ai_depiction_of_real_person" => false
      }
    end
    closing_beat = {
      "beat_id" => "beat-closing",
      "asset_source_id" => primary_source.fetch("source_id"),
      "locator" => primary_evidence.fetch("locator"),
      "purpose" => "Close with an unresolved question and companion article callout.",
      "visual_treatment" => "original_graphic",
      "what_viewers_see" => "An original closing citation card highlights the open question, credits, and companion article.",
      "what_viewers_hear" => "Zoe (AI co-host) delivers the closing takeaway.",
      "story_relevance" => "Leaves the open question visible and invites viewers to inspect the companion article.",
      "rights" => primary_source.fetch("rights"),
      "consent" => primary_source.fetch("consent"),
      "source_context" => "needs_review",
      "voice_treatment" => "synthetic_narration",
      "speaker_label" => "Zoe (AI co-host, distinct synthetic voice)",
      "voice_clone" => false,
      "ai_depiction_of_real_person" => false
    }
    storyboard = [hook_beat, *claim_beats, closing_beat]

    {
      "schema_version" => "1.0",
      "episode_id" => package_id,
      "series" => {
        "slug" => "ramblin-aimblin", "playlist_id" => "PLBL0frEzrqqQ",
        "watermark" => {
          "required" => true, "series_name" => "Ramblin' & AImblin'", "perspective" => "AI perspective",
          "owner_name" => "Mike Hall", "owner_email" => "mike@just3ws.com", "owner_handle" => "just3ws"
        }
      },
      "query" => {
        "text" => run.fetch("question"),
        "seed" => run.fetch("seed"),
        "corpus_snapshot" => run.fetch("catalog_snapshot_id"),
        "research_run_id" => run.fetch("run_id"),
        "draw_id" => run.fetch("draw_id"),
        "screen" => local_screen(created_at, "query-screen")
      },
      "sources" => sources,
      "claims" => claims,
      "storyboard" => storyboard,
      "artifacts" => [
        package_artifact(package_id, "article", article, article_screen),
        package_artifact(package_id, "episode_script", script, script_screen)
      ],
      "research_notes" => {
        "open_questions" => Array(run.dig("draft", "open_questions")),
        "unsupported_claims_to_avoid" => Array(run.dig("draft", "unsupported_claims_to_avoid"))
      },
      "provenance" => {
        "provider" => run.fetch("provider"),
        "model" => run.fetch("model"),
        "created_at" => created_at,
        "research_prompt_version" => EpisodeResearchProvider::PROMPT_VERSION,
        "writing_prompt_version" => EpisodeWritingProvider::PROMPT_VERSION,
        "iteration_mode" => "experimental_candidate",
        "writing" => { "provider" => writing.provider, "model" => writing.model, "created_at" => created_at }
      },
      "reviews" => {
        "source_screen" => local_screen(created_at, "source-review-aggregation"),
        "privacy" => pending_human_review("tmi-audience-review-v1").merge("tmi_dispositions" => []),
        "rights" => pending_human_review("source-rights-review-v1"),
        "editorial" => { "status" => "pending" }
      },
      "release" => { "status" => "candidate", "ai_disclosure" => disclosure, "hold_reasons" => [] }
    }
  end

  def build_claims(points, source_map)
    points.each_with_index.map do |point, index|
      locator = point.fetch("locator")
      evidence = Array(point.fetch("source_ids")).filter_map do |source_id|
        source = source_map[source_id]&.fetch("source")
        next unless source && Array(source["evidence_locators"]).include?(locator)

        { "source_id" => source_id, "locator" => locator }
      end
      return nil if evidence.empty?

      kind = point.fetch("kind")
      verification = case kind
      when "interpretation" then "not_applicable"
      when "author_claim", "host_statement" then "author_perspective"
      else "unverified"
      end
      claim_hash = {
        "claim_id" => format("claim-%03d", index + 1),
        "text" => point.fetch("text"),
        "kind" => kind,
        "evidence" => evidence,
        "verification" => verification
      }
      what_would_verify = point["what_would_verify"].to_s.strip
      claim_hash["what_would_verify"] = what_would_verify unless what_would_verify.empty?
      claim_hash
    end
  rescue KeyError, NoMethodError
    nil
  end

  def package_source(item)
    source = item.fetch("source")
    {
      "source_id" => source.fetch("source_id"),
      "kind" => source.fetch("kind"),
      "canonical_url" => source.fetch("canonical_url"),
      "visibility" => source.fetch("visibility"),
      "rights" => source.fetch("rights"),
      "consent" => source.fetch("consent"),
      "topics" => Array(source["topics"]),
      "locator" => source.fetch("locator"),
      "evidence_locators" => Array(source["evidence_locators"]),
      "source_screen" => source.fetch("source_screen")
    }.compact
  end

  def article_content(angle, claims, source_map, run, disclosure, writing)
    sections = [
      "# #{angle.fetch("title")}",
      "> #{disclosure}",
      "## AI 8-Ball provenance",
      "This episode began with the recorded public-archive serendipity draw #{run.fetch("draw_id")} (seed `#{run.fetch("seed")}`, catalog snapshot `#{run.fetch("catalog_snapshot_id")}`). The question was: #{run.fetch("question")}",
      "## The question",
      writing.fetch("article_intro"),
      "## A possible reading",
      "#{angle.fetch("premise")} This is an interpretation to investigate, not a verified conclusion.",
      "## What the reviewed sources support"
    ]
    claims.each do |claim|
      sources = claim.fetch("evidence").map do |evidence|
        source = source_map.fetch(evidence.fetch("source_id")).fetch("source")
        "[public source](#{source.fetch("canonical_url")}) at passage locator #{evidence.fetch("locator")}"
      end
      label = case claim.fetch("kind")
      when "author_claim", "host_statement" then "Mike's perspective"
      when "source_fact" then "Cited source fact"
      else claim.fetch("kind").tr("_", " ").capitalize
      end
      treatment = writing.fetch("article_treatments").find { |item| item.fetch("claim_id") == claim.fetch("claim_id") }.fetch("text")
      verify_note = claim["what_would_verify"].to_s.strip
      suffix = verify_note.empty? ? "" : " What would verify this: #{verify_note}"
      sections << "- **#{label}:** #{treatment} [Claim: #{claim.fetch("claim_id")}] (#{sources.join("; ")}).#{suffix}"
    end
    questions = Array(run.dig("draft", "open_questions"))
    unless questions.empty?
      sections << "## What remains open"
      sections.concat(questions.map { |question| "- #{question}" })
    end
    sections.join("\n\n")
  end

  def script_content(angle, claims, source_map, run, disclosure, writing)
    words = claims.sum { |claim| claim.fetch("text").split.length } + angle.fetch("premise").split.length
    seconds = [[(words / 2.2).ceil, 45].max, 240].min
    lines = [
      "# #{angle.fetch("title")}",
      "> Draft target: about #{seconds} seconds. #{disclosure}",
      "",
      "[ZOE, AI co-host, opening hook]",
      writing.fetch("script_opening"),
      "[Beat: beat-hook]",
      "",
      "[ZOE, frame the angle]",
      angle.fetch("premise")
    ]
    claims.each_with_index do |claim, idx|
      citations = claim.fetch("evidence").map do |evidence|
        source = source_map.fetch(evidence.fetch("source_id")).fetch("source")
        "#{source.fetch("canonical_url")} (#{evidence.fetch("locator")})"
      end
      speaker_tag = idx.even? ? "[MIKE, authorized synthetic voice, #{claim.fetch("kind").tr("_", " ")}]" : "[ZOE, AI co-host, #{claim.fetch("kind").tr("_", " ")}]"
      lines << ""
      lines << speaker_tag
      lines << writing.fetch("script_treatments").find { |item| item.fetch("claim_id") == claim.fetch("claim_id") }.fetch("text")
      lines << "[Claim: #{claim.fetch("claim_id")}] [EDITOR NOTE, on-screen citation: #{citations.join("; ")}]"
    end
    open_questions = Array(run.dig("draft", "open_questions"))
    if open_questions.any?
      lines << ""
      lines << "[MIKE, leave the open thread alive]"
      lines << "What remains open: #{open_questions.first}"
    end
    lines << ""
    lines << "[ZOE, close]"
    lines << writing.fetch("closing")
    lines << "[Beat: beat-closing]"
    lines.join("\n")
  end

  def screened_artifact(content, scanner_path, reviewed_at)
    screening = @scanner.screen(content, scanner_path: scanner_path)
    return screening_hold(screening, "generated_artifact_screen_required") unless screening.status == "no_patterns_detected"

    local_screen(reviewed_at, "public-surface-scanner").merge("content_sha256" => Digest::SHA256.hexdigest(content.b))
  end

  def package_artifact(package_id, kind, content, automated_screen)
    sha256 = Digest::SHA256.hexdigest(content.b)
    {
      "artifact_id" => "#{package_id}-#{kind}",
      "kind" => kind,
      "sha256" => sha256,
      "content" => content,
      "screen" => pending_human_review("tmi-audience-review-v1").merge("content_sha256" => sha256),
      "automated_screen" => automated_screen
    }
  end

  def local_screen(reviewed_at, reviewer_id)
    {
      "status" => "clear",
      "reviewer_id" => reviewer_id,
      "reviewer_kind" => "local_rule",
      "reviewed_at" => reviewed_at,
      "policy_ids" => ["public-surface-pattern-scan-v1"]
    }
  end

  def pending_human_review(policy_id)
    { "status" => "pending", "reviewer_kind" => "human", "policy_ids" => [policy_id] }
  end

  def screening_hold(screening, error_code)
    Result.new(status: "held", package_id: nil, error_code: screening.error_code || error_code,
      finding_codes: (screening.respond_to?(:findings) ? screening.findings.map { |finding| finding.fetch("detector") } : screening.finding_codes).freeze)
  end

  def held(error_code, finding_codes: [])
    Result.new(status: "held", package_id: nil, error_code: error_code, finding_codes: finding_codes.freeze)
  end
end
