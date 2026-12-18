# frozen_string_literal: true

class BlockageReportService
  REPORTABLE_STATUSES = %w[blocked failed].freeze

  def call(asset_ids: nil, target_slug: nil, statuses: REPORTABLE_STATUSES)
    statuses = Array(statuses).map(&:to_s) & %w[blocked failed enriched]
    statuses = REPORTABLE_STATUSES if statuses.empty?
    scope = MediaAsset.includes(:media_target, :editorial_review).where(status: statuses).order(:updated_at, :id)
    scope = scope.joins(:media_target).where(media_targets: { slug: target_slug }) if target_slug.present?
    scope = scope.where(id: asset_ids) if asset_ids.present?
    assets = scope.to_a
    assets.select! { |asset| !asset.enriched? || asset.error_message.to_s.match?(/quota|cooldown/i) }
    items = assets.map { |asset| item_for(asset) }

    {
      schema_version: 1,
      generated_at: Time.current.utc.iso8601,
      read_only: true,
      total: items.size,
      by_status: items.group_by { |item| item[:status] }.transform_values(&:size),
      by_reason: items.group_by { |item| item[:reason_code] }.transform_values(&:size),
      by_resolution: items.group_by { |item| item[:resolution_kind] }.transform_values(&:size),
      self_resolves_count: items.count { |item| item[:self_resolves] },
      operator_action_count: items.count { |item| !item[:self_resolves] },
      items: items
    }
  end

  private

  def item_for(asset)
    guard_report = MediaPublicationGuardService.new.call(asset)
    code = reason_code(asset)
    action = remediation(code, asset, guard_report)
    {
      asset_id: asset.id,
      filename: asset.filename,
      title: asset.title.presence || asset.filename,
      target_slug: asset.media_target&.slug,
      status: asset.status,
      updated_at: asset.updated_at.utc.iso8601,
      age_hours: ((Time.current - asset.updated_at) / 3600.0).round(1),
      reason_code: code,
      reason: reason_summary(code),
      detail: safe_detail(code, asset),
      guard_reasons: guard_report[:blocking_guards].map do |guard|
        { key: guard[:key], label: guard[:label], bypassable: guard[:bypassable], override_available: guard[:override_available] }
      end,
      resolution_kind: action[:kind],
      self_resolves: action[:self_resolves],
      resolves_when: action[:resolves_when],
      remediation_steps: action[:steps],
      bypassable_rules: action[:bypassable_rules],
      cockpit_path: "/media_assets/#{asset.id}"
    }
  end

  def reason_code(asset)
    error = asset.error_message.to_s
    return "episode_release_evidence" if error.match?(/Episode release guard|Episode release evidence required/i)
    return "technical_quality_failure" if error.match?(/Technical quality guard/i) || asset.sidecar_data.to_h.dig("auto_grade", "overall", "score") == "fail"
    return "editorial_review" if error.match?(/Editorial review/i)
    return "profanity_review" if error.match?(/Profanity review required/i)
    return "title_review" if error.match?(/Title review/i)
    return "duplicate_identity" if error.match?(/Content identity|duplicate conflict/i)
    return "quota_wait" if error.match?(/quota|cooldown/i)
    return "audio_stream_missing" if error.match?(/audio extraction failed|does not contain any stream/i)
    return "missing_transcription" if error.match?(/transcription is required|missing transcript text|WebVTT/i)

    asset.blocked? ? "other_blocked" : "technical_failure"
  end

  def reason_summary(code)
    {
      "editorial_review" => "Publication is held for a human decision on quality, consent, rights, sensitive content, and metadata.",
      "episode_release_evidence" => "A named source, package, render, caption, or article verification failed.",
      "technical_quality_failure" => "The AV auto-grade found a technical failure that needs repair before publication.",
      "title_review" => "The title needs operator review before upload or title synchronization can continue.",
      "profanity_review" => "Unresolved F-word transcript cues need a Bleep or Keep decision before publication.",
      "duplicate_identity" => "The pipeline cannot establish whether this recording duplicates an existing asset.",
      "quota_wait" => "YouTube quota or cooldown is delaying publication; this is a temporary dispatch hold.",
      "audio_stream_missing" => "The source has no readable audio stream for transcription; this is a media or processing issue, not a queue delay.",
      "missing_transcription" => "The publication contract requires transcript text and WebVTT captions, but one or both are missing.",
      "other_blocked" => "The asset has an operator hold whose specific rule needs inspection.",
      "technical_failure" => "A processing or publication operation failed and will not clear simply by waiting."
    }.fetch(code)
  end

  def safe_detail(code, asset)
    return asset.error_message.to_s.lines.last.to_s.strip.presence || asset.error_message.to_s if code == "episode_release_evidence"
    return asset.sidecar_data.to_h.dig("auto_grade", "overall", "summary").presence || asset.error_message.to_s if code == "technical_quality_failure"
    return "FFmpeg audio extraction failed because the input exposed no audio stream." if code == "audio_stream_missing"
    return "Transcript text: #{asset.transcript_text.present? ? 'present' : 'missing'}; WebVTT: #{asset.transcript_vtt.present? ? 'present' : 'missing'}." if code == "missing_transcription"
    if code == "profanity_review"
      cues = ProfanityReviewService.unresolved_candidates(asset)
      timestamps = cues.map do |cue|
        confidence = cue.confidence ? "#{(cue.confidence * 100).round}%" : "confidence unavailable"
        "#{format('%.2f', cue.start_s)}-#{format('%.2f', cue.end_s)}s (#{confidence}, #{cue.confidence_band})"
      end
      return "#{cues.length} unresolved F-word cue(s): #{timestamps.join('; ')}."
    end
    return "Current lifecycle state: #{asset.status}." if code == "technical_failure"

    nil
  end

  def remediation(code, asset, guard_report)
    case code
    when "episode_release_evidence"
      codes = EpisodeAutomatedPipelineReleasePolicyService.new.verify(asset, verify_media: false).error_codes
      { kind: "repair_named_guard", self_resolves: false,
        steps: ["Resolve the named episode release checks: #{codes.any? ? codes.join(', ') : 'episode_release_clearance_record_failed'}.", "Re-run enrichment after the package, source catalog, render, captions, and paired article agree."], bypassable_rules: [] }
    when "technical_quality_failure"
      { kind: "repair_media", self_resolves: false,
        steps: [asset.sidecar_data.to_h.dig("auto_grade", "overall", "summary").presence || "Repair the AV quality failure and reprocess the asset."], bypassable_rules: [] }
    when "editorial_review"
      { kind: "human_review", self_resolves: false, steps: ["Complete the asset's editorial and rights review in the cockpit.", "If cleared, the pipeline dispatches publication automatically."], bypassable_rules: [] }
    when "title_review"
      { kind: "human_review", self_resolves: false, steps: ["Review the transcript and title candidate.", "Set or approve a supported title, then save the asset."], bypassable_rules: [] }
    when "profanity_review"
      { kind: "human_review", self_resolves: false, steps: ["Review every flagged cue and choose Bleep or Keep.", "Adjust bleep boundaries to the utterance, then save the decisions so the delivery copy can be rendered."], bypassable_rules: [] }
    when "duplicate_identity"
      { kind: "identity_review", self_resolves: false, steps: ["Run `mp duplicates --ids ID[,ID] --level stored` to compare the cheapest evidence.", "Resolve the canonical asset link only when the evidence supports it."], bypassable_rules: [] }
    when "quota_wait"
      { kind: "automatic_after_trigger", self_resolves: true, resolves_when: "Quota resets and the background publish dispatcher runs.", steps: ["Wait for the quota reset and automatic dispatch.", "If it remains queued after reset, inspect worker and quota status."], bypassable_rules: [] }
    when "audio_stream_missing"
      rules = guard_report[:transcription_bypass_available] ? [guard_report[:transcription_bypass_rule]] : []
      steps = ["If the file should contain sound, inspect or repair the source, then reprocess transcription."]
      steps << "If silent video is intentional, use the asset-page no-audio/transcription bypass when all other gates are clear." if rules.any?
      steps << "Resolve the listed non-bypassable guards first; the audio/transcription exception is unavailable while they remain active." if rules.empty? && guard_report[:blocking_guards].any? { |guard| ![MediaPublicationGuardService::AUDIO_STREAM_RULE, MediaPublicationGuardService::TRANSCRIPTION_RULE].include?(guard[:key]) }
      { kind: "source_repair_or_operator_choice", self_resolves: false, steps: steps, bypassable_rules: rules }
    when "missing_transcription"
      rules = guard_report[:transcription_bypass_available] ? [guard_report[:transcription_bypass_rule]] : []
      steps = ["Re-run transcription if captions are expected."]
      steps << "Otherwise use the asset-page bypass to publish without transcript or captions." if rules.any?
      { kind: "operator_choice", self_resolves: false, steps: steps, bypassable_rules: rules }
    when "other_blocked"
      { kind: "inspect_guard", self_resolves: false, steps: ["Open the asset page and resolve each listed guard."], bypassable_rules: [] }
    else
      { kind: "repair_then_retry", self_resolves: false, steps: ["Inspect the failure class, repair the source or processing step, then use the appropriate recovery action."], bypassable_rules: [] }
    end
  end
end
