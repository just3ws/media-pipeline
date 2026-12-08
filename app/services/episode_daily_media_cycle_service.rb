# frozen_string_literal: true

require "digest"
require_relative "episode_daily_cycle_store"
require_relative "episode_package_draft_store"
require_relative "episode_narration_bundle_service"
require_relative "episode_render_bundle_service"
require_relative "episode_automated_render_bundle_review_service"
require_relative "episode_pipeline_handoff_service"

class EpisodeDailyMediaCycleService
  Result = Data.define(:status, :cycle_key, :bundle_id, :filename, :article_url, :error_code) do
    def staged? = status == "staged"
  end

  def initialize(
    cycle_store: EpisodeDailyCycleStore.new,
    package_store: EpisodePackageDraftStore.new,
    narration: EpisodeNarrationBundleService.new,
    renderer: EpisodeRenderBundleService.new,
    bundle_review: EpisodeRenderBundleReviewService.new,
    media_reviewer: EpisodeAutomatedRenderBundleReviewService.new,
    handoff: EpisodePipelineHandoffService.new
  )
    @cycle_store, @package_store, @narration, @renderer, @bundle_review =
      cycle_store, package_store, narration, renderer, bundle_review
    @media_reviewer, @handoff = media_reviewer, handoff
  end

  def run(cycle_key:, now: Time.now.utc)
    cycle = @cycle_store.read(cycle_key)
    return held(cycle_key, "daily_cycle_unavailable") unless cycle
    return staged_from_record(cycle_key, cycle) if cycle["status"] == "staged"

    if cycle["status"] == "package_ready"
      checkpoint = @cycle_store.advance(cycle_key: cycle_key, status: "rendering", now: now)
      return held(cycle_key, checkpoint.error_code || "cycle_checkpoint_failed") unless checkpoint.advanced?
      cycle = checkpoint.record
    elsif cycle["status"] == "rendering"
      claim = @cycle_store.claim(cycle_key: cycle_key, trigger: "manual", now: now)
      return held(cycle_key, claim.error_code || claim.status) unless claim.status == "resumed"
      cycle = claim.record
    elsif cycle["status"] != "rendered"
      return held(cycle_key, "approved_package_not_ready")
    end

    package_id, package_sha256 = package_identity(cycle)
    return hold_cycle(cycle_key, "package_checkpoint_missing", now) unless package_id && package_sha256
    package_record = @package_store.read(package_id)
    return hold_cycle(cycle_key, "approved_package_unavailable", now) unless approved_package?(package_record, package_sha256)

    bundle = existing_bundle(cycle)
    unless bundle
      plan = narration_plan(package_record)
      return hold_cycle(cycle_key, "narration_plan_unavailable", now) unless plan

      narration_result = @narration.narrate(plan)
      return hold_cycle(cycle_key, narration_result.error_codes.first || "narration_held", now) unless narration_result.ready?

      rendered = @renderer.render(
        package_id: package_id, expected_package_sha256: package_sha256,
        render_plan: render_plan(package_record, narration_result)
      )
      return hold_cycle(cycle_key, rendered.error_codes.first || "render_held", now) unless rendered.rendered?

      bundle = { "bundle_id" => rendered.bundle_id, "sha256" => rendered.bundle_sha256 }
      checkpoint = @cycle_store.advance(cycle_key: cycle_key, status: "rendered", now: now,
        evidence: { "bundle_id" => bundle.fetch("bundle_id"), "sha256" => bundle.fetch("sha256") })
      return held(cycle_key, checkpoint.error_code || "cycle_checkpoint_failed") unless checkpoint.advanced?
      cycle = checkpoint.record
    end

    reviewed = @media_reviewer.review(bundle_id: bundle.fetch("bundle_id"), expected_bundle_sha256: bundle.fetch("sha256"))
    return hold_cycle(cycle_key, reviewed.error_codes.first || "media_review_held", now) unless reviewed.clear?

    slug = article_slug(package_record.fetch("package"), cycle_key)
    return hold_cycle(cycle_key, "article_slug_unavailable", now) unless slug

    staged = @handoff.stage(bundle_id: bundle.fetch("bundle_id"), expected_bundle_sha256: bundle.fetch("sha256"), article_slug: slug)
    return hold_cycle(cycle_key, staged.error_codes.first || "media_handoff_held", now) unless staged.staged?

    checkpoint = @cycle_store.advance(cycle_key: cycle_key, status: "staged", now: now,
      evidence: { "bundle_id" => bundle.fetch("bundle_id"), "article_slug" => slug,
        "sha256" => bundle.fetch("sha256") })
    return held(cycle_key, checkpoint.error_code || "cycle_checkpoint_failed") unless checkpoint.advanced?

    Result.new("staged", cycle_key, bundle.fetch("bundle_id"), "#{slug}.mp4", staged.article_url, nil)
  rescue StandardError => error
    Rails.logger.error("EpisodeDailyMediaCycleService failed: #{error.class} #{error.backtrace&.first}")
    held(cycle_key, "daily_media_cycle_failed")
  end

  private

  def package_identity(cycle)
    event = cycle.fetch("events").reverse.find { |item| item["status"] == "package_ready" }
    [event&.dig("evidence", "package_id"), event&.dig("evidence", "sha256")]
  end

  def approved_package?(record, expected_sha256)
    record && record["status"] == "approved_for_render" && record["package_sha256"] == expected_sha256 &&
      record.dig("review", "reviewer_kind") == "automated" &&
      record.dig("review", "policy_id") == EpisodePackageDraftStore::AUTOMATED_RELEASE_POLICY_ID &&
      record.dig("review", "package_sha256") == expected_sha256
  end

  def narration_plan(record)
    package = record.fetch("package")
    script = package.fetch("artifacts").find { |artifact| artifact["kind"] == "episode_script" }.fetch("content")
    lines = script.lines.map(&:strip)
    primary_voice = selected_voice
    two_voice = primary_voice == "macos:Zoe (Premium)" && ENV["EPISODE_NARRATION_VOICE"].to_s.strip.empty?
    beats = package.fetch("storyboard").each_with_index.map do |beat, idx|
      beat_id = beat.fetch("beat_id")
      claim_id = "claim-#{beat_id.delete_prefix("beat-")}"
      marker = lines.index { |line| line.include?("[Beat: #{beat_id}]") } ||
        lines.index { |line| line.include?("[Claim: #{claim_id}]") }
      return nil unless marker

      narrator = lines[0...marker].rindex { |line| line.start_with?("[AI NARRATOR,", "[MIKE,", "[ZOE,") }
      return nil unless narrator

      spoken = lines[(narrator + 1)...marker].reject { |line| line.empty? || line.start_with?("[") }
      spoken = spoken.flat_map { |line| chunks(line) }
      return nil if spoken.empty? || spoken.length > 12

      beat_hash = { "beat_id" => beat_id, "source_id" => beat.fetch("asset_source_id"), "lines" => spoken }
      if two_voice
        male_voice = EpisodeNarrationBundleService.mike_voice_available? ?
          EpisodeConfig::MIKE_VOICE_ID : "macos:Daniel (English (UK))"
        beat_hash["voice"] = (beat_id == "beat-hook" || beat_id == "beat-closing" || idx.even?) ?
          "macos:Zoe (Premium)" : male_voice
      end
      beat_hash
    end

    {
      "schema_version" => "1.0", "package_id" => record.fetch("package_id"),
      "package_sha256" => record.fetch("package_sha256"), "voice" => primary_voice,
      "speed_wpm" => 175, "pitch" => 42, "beats" => beats
    }
  end

  def selected_voice
    requested = ENV["EPISODE_NARRATION_VOICE"].to_s.strip
    return requested if EpisodeNarrationBundleService::ALLOWED_VOICES.include?(requested)
    return "macos:Zoe (Premium)" if File.executable?(EpisodeNarrationBundleService::MACOS_SAY)

    "en-us"
  end

  def render_plan(record, narration)
    package = record.fetch("package")
    outputs = narration.beats.index_by { |beat| beat.fetch("beat_id") }
    beats = package.fetch("storyboard").map do |beat|
      audio = outputs.fetch(beat.fetch("beat_id"))
      {
        "beat_id" => beat.fetch("beat_id"), "source_id" => beat.fetch("asset_source_id"),
        "visual_path" => nil, "visual_sha256" => nil,
        "audio_path" => audio.fetch("audio_path"), "audio_sha256" => audio.fetch("audio_sha256"),
        "captions" => audio.fetch("captions_path"), "captions_sha256" => audio.fetch("captions_sha256"),
        "captions_media_sha256" => audio.fetch("audio_sha256"),
        "duration_seconds" => audio.fetch("duration_seconds")
      }
    end
    total_seconds = narration.beats.sum { |beat| beat.fetch("duration_seconds").to_f }
    format_name = total_seconds <= 180.0 ? "short" : "anchor"
    { "schema_version" => "1.0", "package_id" => record.fetch("package_id"),
      "package_sha256" => record.fetch("package_sha256"), "format" => format_name, "beats" => beats }
  end

  def chunks(line)
    words = line.split(/\s+/)
    words.each_with_object([""]) do |word, lines|
      if lines.last.empty? || "#{lines.last} #{word}".length <= 600
        lines[-1] = [lines.last, word].reject(&:empty?).join(" ")
      else
        lines << word
      end
    end
  end

  def article_slug(package, cycle_key)
    title = package.fetch("artifacts").find { |artifact| artifact["kind"] == "article" }
      &.fetch("content", "")&.match(/\A#\s+(.+)$/)&.captures&.first
    base = title.to_s.unicode_normalize(:nfkd).encode("ASCII", invalid: :replace, undef: :replace, replace: "")
      .downcase.gsub(/[^a-z0-9]+/, "-").gsub(/\A-+|-+\z/, "")[0, 80].to_s.gsub(/-+\z/, "")
    return if base.empty?

    "#{base}-#{cycle_key.downcase.gsub(/[^a-z0-9]/, "")}"
  end

  def existing_bundle(cycle)
    event = cycle.fetch("events").reverse.find { |item| item["status"] == "rendered" }
    bundle_id = event&.dig("evidence", "bundle_id")
    sha256 = event&.dig("evidence", "sha256")
    return unless bundle_id && sha256
    return unless @bundle_review.verified_bundle(bundle_id: bundle_id, expected_bundle_sha256: sha256)

    { "bundle_id" => bundle_id, "sha256" => sha256 }
  end

  def staged_from_record(cycle_key, cycle)
    event = cycle.fetch("events").reverse.find { |item| item["status"] == "staged" }
    evidence = event&.fetch("evidence", {}) || {}
    slug = evidence["article_slug"]
    return held(cycle_key, "staged_handoff_checkpoint_missing") unless slug

    Result.new("staged", cycle_key, evidence["bundle_id"], "#{slug}.mp4",
      "https://www.just3ws.com/ai/series/ramblin-aimblin/#{slug}/", nil)
  end

  def hold_cycle(cycle_key, code, now)
    reason = code.to_s.downcase.gsub(/[^a-z0-9_]/, "_").gsub(/\A_+|_+\z/, "")[0, 64]
    reason = "media_cycle_held" unless reason.match?(/\A[a-z][a-z0-9_]*\z/)
    Rails.logger.warn("EpisodeDailyMediaCycleService: held cycle #{cycle_key} (#{reason})") if defined?(Rails) && Rails.logger
    @cycle_store.advance(cycle_key: cycle_key, status: "held", now: now, reason_code: reason)
    held(cycle_key, reason)
  end

  def held(cycle_key, code)
    Result.new("held", cycle_key, nil, nil, nil, code)
  end
end
