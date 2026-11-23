# frozen_string_literal: true

# PipelineClassifierService implements the local System-One decision classifier
# and self-healing error triage router (ported and enhanced from bin/lib/pipeline_classifier.rb).
#
# Evaluates candidate transcripts, exceptions, and metadata against discrete option sets,
# returning strictly typed probability distributions and routing decisions with zero external cloud egress.
class PipelineClassifierService
  ARCHETYPES = %w[freeform_field_notes structured_errata technical_rewatch game_architecture_and_demos].freeze
  ERROR_ACTIONS = %w[
    upstream_quota_blocked
    transient_network_retry
    local_source_read_recovery
    audio_codec_resample
    credential_refresh
    editorial_review_hold
    quarantine_operator_review
  ].freeze

  ARCHETYPE_MARKERS = {
    "freeform_field_notes" => {
      keywords: %w[walking trail morning mosquitoes hood woods suburban park weather path ramble ramblin casual stroll stream],
      weight: 1.5
    },
    "structured_errata" => {
      keywords: %w[errata demonstration dsp frequency waterfall 60hz 345kv clock drift scipy filter antenna hardware bug fix reproduction dehum],
      weight: 2.0
    },
    "technical_rewatch" => {
      keywords: %w[rewatch movement curriculum scna railsconf goto chicago alt.net thoughtworks interview craftsmanship legacy paired episode acts],
      weight: 1.8
    },
    "game_architecture_and_demos" => {
      keywords: %w[phalanx duel card tabletop combat formation suits diamonds hearts clubs spades carryover],
      weight: 2.0
    }
  }.freeze

  ERROR_MARKERS = {
    "upstream_quota_blocked" => {
      patterns: [
        /quotaExceeded/i,
        /exceeded.*quota/i,
        /dailyLimitExceeded/i,
        /userRateLimitExceeded/i,
        /rateLimitExceeded/i,
        /quota.*limit/i,
        /quota.*error/i
      ],
      weight: 4.5,
      remediation: "Defer to blocked queue; automatic unblock will resume at 02:00 AM CT (00:00 PT) Pacific quota reset."
    },
    "transient_network_retry" => {
      patterns: [
        /connection reset/i,
        /timeout/i,
        /econnreset/i,
        /etimedout/i,
        /503 service unavailable/i,
        /500 internal server error/i,
        /502 bad gateway/i,
        /504 gateway timeout/i,
        /429 too many requests/i,
        /backend error/i,
        /rate limit/i,
        /chunk upload failed/i,
        /broken pipe/i,
        /tls_retry_write_records failure/i
      ],
      weight: 3.0,
      remediation: "Transient network or upstream HTTP 5xx fault; safe for automatic exponential backoff retry."
    },
    "local_source_read_recovery" => {
      patterns: [
        /resource deadlock avoided/i,
        /errno::?edeadlk/i,
        /deadlock avoided.*read/i
      ],
      weight: 5.0,
      remediation: "The media source read failed while streaming the upload. Confirm the source is fully copied into local lane staging and readable there, then retry. Do not retry directly from a Google Drive File Provider path."
    },
    "audio_codec_resample" => {
      patterns: [
        /invalid audio stream/i,
        /unsupported sample rate/i,
        /unsupported codec/i,
        /pcm_s16le conversion error/i,
        /corrupted.*audio/i,
        /ffmpeg.*error/i,
        /sample rate/i,
        /channel count/i
      ],
      weight: 3.0,
      remediation: "Audio container or codec fault; inspect container with ffprobe or run dehum/ffmpeg resampling."
    },
    "credential_refresh" => {
      patterns: [
        /invalid_grant/i,
        /token expired/i,
        /authorization failed/i,
        /unauthorized/i,
        /401 unauthorized/i,
        /oauth/i,
        /credentials missing/i
      ],
      weight: 3.5,
      remediation: "OAuth2 token expired or revoked; refresh YouTube OAuth credentials before re-queuing."
    },
    "editorial_review_hold" => {
      patterns: [
        /editorial review required/i,
        /title review required/i,
        /confirm recording quality, consent, rights/i
      ],
      weight: 5.0,
      remediation: "Operational publication hold; complete editorial review in the cockpit to release or discard."
    },
    "quarantine_operator_review" => {
      patterns: [
        /nomethoderror/i,
        /syntaxerror/i,
        /typeerror/i,
        /argumenterror/i,
        /no such file or directory/i,
        /fatal/i,
        /unhandled/i
      ],
      weight: 2.5,
      remediation: "Application or filesystem exception; inspect stack trace in quarantine modal and re-queue after fix."
    }
  }.freeze

  class << self
    def normalize_distribution(raw_scores)
      return {} if raw_scores.empty?

      max_score = raw_scores.values.max || 0.0
      exp_scores = raw_scores.transform_values { |score| Math.exp(score - max_score) }
      total_exp = exp_scores.values.sum

      if total_exp <= 0.0
        uniform = (1.0 / raw_scores.size).round(4)
        return raw_scores.keys.index_with { uniform }
      end

      exp_scores.transform_values { |v| (v / total_exp).round(4) }
    end

    def classify_archetype(text, filename: nil)
      clean_text = text.to_s.downcase
      scores = ARCHETYPES.index_with { 0.5 }

      ARCHETYPE_MARKERS.each do |archetype, cfg|
        cfg[:keywords].each do |kw|
          count = clean_text.scan(/\b#{Regexp.escape(kw)}\b/).size
          scores[archetype] += (count * cfg[:weight]) if count.positive?
        end
      end

      if filename.present?
        fn = filename.to_s.downcase
        scores["freeform_field_notes"] += 3.0 if fn.start_with?("vid_") || fn.include?("ramblin")
        scores["structured_errata"] += 3.0 if fn.include?("errata") || fn.include?("dehum")
        scores["game_architecture_and_demos"] += 3.0 if fn.include?("phalanx")
      end

      probabilities = normalize_distribution(scores)
      best_option, highest_prob = probabilities.max_by { |_opt, prob| prob }
      matched = ARCHETYPE_MARKERS.dig(best_option, :keywords)&.select { |kw| clean_text.include?(kw) } || []

      {
        decision: best_option,
        confidence: highest_prob,
        probabilities: probabilities,
        rationale: matched.any? ? "Matched domain markers: #{matched.first(4).join(', ')}" : "Default confidence distribution across option set"
      }
    end

    def classify_error_triage(error_message, backtrace: [])
      frames = Array(backtrace)
      app_frames = frames.select { |frame| frame.match?(%r{/(?:app|lib)/}) }.first(12)
      diagnostic_frames = (frames.first(8) + app_frames).uniq
      full_diagnostic = [error_message.to_s, diagnostic_frames.join("\n")].join("\n")
      scores = ERROR_ACTIONS.index_with { 0.0 }
      matched_rules = []

      ERROR_MARKERS.each do |action, cfg|
        cfg[:patterns].each do |pattern|
          next unless full_diagnostic.match?(pattern)

          scores[action] += cfg[:weight]
          matched_rules << action
        end
      end

      matched_rules.uniq!
      best_action = if matched_rules.empty?
        "quarantine_operator_review"
      else
        matched_rules.max_by { |action| scores[action] }
      end

      {
        decision: best_action,
        matched_rules: matched_rules,
        rationale: matched_rules.any? ? "Matched diagnostic rule: #{matched_rules.join(', ')}" : "No known diagnostic rule matched; routed to operator review.",
        remediation: ERROR_MARKERS.dig(best_action, :remediation),
        diagnostic: error_message.to_s.strip
      }
    end
  end
end
