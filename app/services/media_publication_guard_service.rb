# frozen_string_literal: true

class MediaPublicationGuardService
  TRANSCRIPTION_RULE = "missing_transcription".freeze
  AUDIO_STREAM_RULE = "missing_audio_stream".freeze
  AUDIO_TRANSCRIPTION_BYPASS_RULE = "missing_audio_and_transcription".freeze

  def bypass_active?(asset, rule)
    entry = Array(asset.sidecar_data.to_h["publication_guard_overrides"]).reverse.find do |item|
      item.to_h["rule"] == rule && item.to_h["active"] == true
    end
    return false unless entry

    asset.media_asset_events.where(event_type: "publication_guard_bypassed").order(created_at: :desc, id: :desc).limit(20).any? do |event|
      event.details.to_h.stringify_keys["rule"] == rule
    end
  end

  def call(asset)
    sidecar = asset.sidecar_data.to_h
    title_review = sidecar.dig("title_review").to_h
    overrides = Array(sidecar["publication_guard_overrides"])
    transcript_override = bypass_active?(asset, TRANSCRIPTION_RULE) || bypass_active?(asset, AUDIO_TRANSCRIPTION_BYPASS_RULE)
    audio_override = bypass_active?(asset, AUDIO_STREAM_RULE) || bypass_active?(asset, AUDIO_TRANSCRIPTION_BYPASS_RULE)
    transcript_missing = asset.video_id.blank? && (asset.transcript_text.blank? || asset.transcript_vtt.blank?)
    audio_missing = asset.video_id.blank? && asset.error_message.to_s.match?(/audio extraction failed|does not contain any stream/i)
    title_required = title_review["status"] == "review_required" || asset.error_message.to_s.match?(/\ATitle review required/i)
    editorial_required = asset.editorial_review_required? && !asset.editorial_publication_cleared?
    episode_release_required = asset.episode_release_evidence_required? && !asset.editorial_publication_cleared?
    episode_release_codes = if episode_release_required
      EpisodeAutomatedPipelineReleasePolicyService.new.verify(asset, verify_media: false).error_codes
    else
      []
    end
    auto_grade = sidecar.dig("auto_grade", "overall").to_h
    technical_quality_failed = auto_grade["score"] == "fail"
    identity_required = asset.duplicate? || asset.error_message.to_s.match?(/Content identity review required|duplicate conflict/i)
    cancellation_required = asset.cancel_requested_at.present? || asset.canceled?
    upload_reconciliation = asset.youtube_upload_session_url.present?
    quota_wait = asset.enriched? && asset.error_message.to_s.match?(/quota|cooldown/i)
    profanity_review_required = asset.blocked? && asset.error_message.to_s.match?(/Profanity review required/i) &&
      ProfanityReviewService.unresolved_candidates(asset).any?

    guards = [
      guard("editorial_review", "Editorial, rights, and sensitive-content review", editorial_required,
        bypassable: false, bypassed: asset.mike_said_so_overridden?("editorial_review"),
        resolution: "Complete the editorial review and clear quality, consent, rights, sensitive-content, and metadata checks."),
      guard("episode_release_evidence", "Episode release evidence", episode_release_required,
        bypassable: false, bypassed: asset.mike_said_so_overridden?("episode_release_evidence"),
        resolution: "Resolve named episode release checks: #{episode_release_codes.any? ? episode_release_codes.join(', ') : 'episode_release_clearance_record_failed'}"),
      guard("technical_quality_failure", "Technical quality failure: #{auto_grade['summary'].presence || 'AV auto-grade failed'}", technical_quality_failed,
        bypassable: false, bypassed: asset.mike_said_so_overridden?("technical_quality_failure"),
        resolution: auto_grade["summary"].presence || "Repair the failed AV quality measurement before publication."),
      guard("title_review", "Title review", title_required,
        bypassable: false, bypassed: asset.mike_said_so_overridden?("title_review"),
        resolution: "Review the transcript and title suggestion; edit or approve the title."),
      guard("profanity_review", "Profanity cue review", profanity_review_required,
        bypassable: false,
        resolution: "Review each unresolved F-word cue in Bleep Chapel, choose Bleep or Keep, and adjust its boundaries before publication."),
      guard("duplicate_identity", "Duplicate or content-identity review", identity_required,
        bypassable: false, resolution: "Compare source evidence and link the correct canonical asset. Do not force-retry an unresolved identity hold."),
      guard("cancellation", "Cancellation or duplicate disposition", cancellation_required,
        bypassable: false, resolution: "Resolve cancellation or restore the asset before publication."),
      guard("upload_reconciliation", "Uncertain YouTube upload session", upload_reconciliation,
        bypassable: false, resolution: "Reconcile the remote upload outcome before attempting another publish."),
      guard(AUDIO_STREAM_RULE, "Audio stream unavailable", audio_missing,
        bypassable: true, bypassed: audio_override, resolution: "Repair the source or explicitly mark this asset as intentionally publishing without audio or captions."),
      guard(TRANSCRIPTION_RULE, "Transcript and caption requirement", transcript_missing,
        bypassable: true, bypassed: transcript_override, resolution: "Repair transcription or explicitly bypass this check to publish without transcript or captions."),
      guard("quota_wait", "YouTube quota wait", quota_wait,
        bypassable: false, self_resolves: true, resolves_when: "Quota becomes available and the background dispatch scan runs.",
        resolution: "Wait for quota recovery; do not retry repeatedly.")
    ]
    guards.each do |item|
      item[:blocks_publication] = item[:triggered] && !item[:bypassed]
      item[:override_available] = [TRANSCRIPTION_RULE, AUDIO_STREAM_RULE].include?(item[:key]) && item[:blocks_publication]
    end

    other_hard_guard = guards.any? do |item|
      item[:blocks_publication] && ![TRANSCRIPTION_RULE, AUDIO_STREAM_RULE].include?(item[:key]) && item[:key] != "quota_wait"
    end
    audio_guard_active = guards.find { |item| item[:key] == AUDIO_STREAM_RULE }[:blocks_publication]
    transcript_guard_active = guards.find { |item| item[:key] == TRANSCRIPTION_RULE }[:blocks_publication]
    bypassable_guard_set = transcript_guard_active && (!audio_missing || audio_guard_active)
    action_available = bypassable_guard_set &&
      !other_hard_guard && %w[failed blocked].include?(asset.status) && asset.video_id.blank? &&
      asset.youtube_upload_session_url.blank? && asset.cancel_requested_at.blank? &&
      asset.file_path.present?
    guards.find { |item| item[:key] == TRANSCRIPTION_RULE }[:override_available] = action_available
    guards.find { |item| item[:key] == AUDIO_STREAM_RULE }[:override_available] = action_available

    blockers = guards.select { |item| item[:blocks_publication] }
    {
      asset_id: asset.id,
      status: asset.status,
      guards: guards,
      blocking_guards: blockers,
      primary_guard: primary_guard(asset, blockers),
      transcription_bypass_available: action_available,
      transcription_bypass_rule: audio_guard_active ? AUDIO_TRANSCRIPTION_BYPASS_RULE : TRANSCRIPTION_RULE,
      operator_identity: "self-declared local_operator"
    }
  end

  private

  def guard(key, label, triggered, bypassable:, resolution:, bypassed: false, self_resolves: false, resolves_when: nil)
    {
      key: key,
      label: label,
      triggered: !!triggered,
      bypassed: !!bypassed,
      bypassable: bypassable,
      blocks_publication: false,
      override_available: false,
      self_resolves: self_resolves,
      resolves_when: resolves_when,
      resolution: resolution
    }
  end

  def primary_guard(asset, blockers)
    error = asset.error_message.to_s
    preferred = if error.match?(/Editorial review/i)
                  "editorial_review"
    elsif error.match?(/Profanity review/i)
                  "profanity_review"
    elsif error.match?(/Episode release evidence/i)
                  "episode_release_evidence"
    elsif error.match?(/Technical quality guard/i)
                  "technical_quality_failure"
    elsif error.match?(/Title review/i)
                  "title_review"
    elsif error.match?(/Content identity|duplicate/i)
                  "duplicate_identity"
    elsif error.match?(/quota|cooldown/i)
                  "quota_wait"
    elsif error.match?(/transcription|transcript|WebVTT/i)
                  TRANSCRIPTION_RULE
    end
    blockers.find { |item| item[:key] == preferred } || blockers.first ||
      (asset.failed? ? { key: "processing_failure", label: "Technical processing failure", resolution: "Inspect the failure category and repair the source or processing step before retrying." } : nil)
  end
end
