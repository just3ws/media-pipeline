# frozen_string_literal: true

class PublicationGuardOverrideService
  TRANSCRIPTION_RULE = MediaPublicationGuardService::TRANSCRIPTION_RULE
  AUDIO_TRANSCRIPTION_BYPASS_RULE = MediaPublicationGuardService::AUDIO_TRANSCRIPTION_BYPASS_RULE
  MAX_RATIONALE_BYTES = 500

  def call(asset:, rule:, rationale:, reviewer: "local_operator")
    rule = rule.to_s
    allowed_rules = [TRANSCRIPTION_RULE, AUDIO_TRANSCRIPTION_BYPASS_RULE]
    raise ArgumentError, "Only the missing-transcription or missing-audio-and-transcription rule can be bypassed." unless allowed_rules.include?(rule)

    rationale = rationale.to_s.strip
    raise ArgumentError, "Record why this transcription check is being bypassed." if rationale.blank?
    raise ArgumentError, "Rationale must be at most #{MAX_RATIONALE_BYTES} characters." if rationale.length > MAX_RATIONALE_BYTES

    asset.with_lock do
      asset.reload
      analysis = MediaPublicationGuardService.new.call(asset)
      audio_guard_active = analysis[:blocking_guards].any? { |guard| guard[:key] == MediaPublicationGuardService::AUDIO_STREAM_RULE }
      if audio_guard_active && rule != AUDIO_TRANSCRIPTION_BYPASS_RULE
        raise ArgumentError, "The missing-audio and missing-transcription guards must be bypassed together."
      end
      required_guards = rule == AUDIO_TRANSCRIPTION_BYPASS_RULE ? [TRANSCRIPTION_RULE, MediaPublicationGuardService::AUDIO_STREAM_RULE] : [TRANSCRIPTION_RULE]
      missing_guards = required_guards - analysis[:blocking_guards].map { |guard| guard[:key] }
      raise ArgumentError, "The selected guard rule is not currently blocking this asset." if missing_guards.any?
      raise ArgumentError, "Another non-bypassable publication guard must be resolved first." unless analysis[:transcription_bypass_available]

      previous_status = asset.status
      data = asset.sidecar_data.to_h.deep_dup
      overrides = Array(data["publication_guard_overrides"]).map(&:deep_dup)
      overrides << {
        "rule" => rule,
        "active" => true,
        "reviewer" => reviewer,
        "reviewer_kind" => "self_declared_local_operator",
        "rationale" => rationale,
        "approved_at" => Time.current.iso8601,
        "effect" => rule == AUDIO_TRANSCRIPTION_BYPASS_RULE ? "publish_without_audio_transcript_or_captions" : "publish_without_transcript_or_captions"
      }
      data["publication_guard_overrides"] = overrides

      asset.transition_queue_dir!("enriched")
      asset.update!(status: :enriched, sidecar_data: data, error_message: nil, error_context: nil)
      asset.record_event!("publication_guard_bypassed", from_status: previous_status, to_status: "enriched", details: {
        "rule" => rule,
        "reviewer" => reviewer,
        "reviewer_kind" => "self_declared_local_operator",
        "rationale" => rationale,
        "transcript_text_present" => asset.transcript_text.present?,
        "transcript_vtt_present" => asset.transcript_vtt.present?,
        "video_id_present" => asset.video_id.present?
      })
      asset.record_event!("publication_retry_enqueued", from_status: previous_status, to_status: "enriched", details: {
        "strategy" => "operator_bypassed_transcription_guard",
        "upload_session_present" => false
      })
    end

    PublishDispatchJob.perform_later
    asset
  end
end
