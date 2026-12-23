# frozen_string_literal: true

require "yaml"

# Synthesizes Panoramic View telemetry, boundary-pair integrity, SLO evaluations,
# downstream ztranscribe status, error ledger entries, and scheduler coverage
# into prioritized monitoring state and actionable audit insights.
class PanoramicAuditService
  SEVERITY_RANK = { "critical" => 0, "warn" => 1, "info" => 2, "ok" => 3 }.freeze
  TERMINAL_RUN_STATUSES = %w[completed failed canceled interrupted duplicate].freeze

  class << self
    def report(since: 7.days.ago, stale_run_hours: 24, open_pair_minutes: 60)
      now = Time.current
      insights = []

      open_pair_stats = audit_boundary_pairs(now: now, open_pair_minutes: open_pair_minutes, insights: insights)
      stale_run_stats = audit_stale_running_runs(now: now, stale_run_hours: stale_run_hours, insights: insights)
      audit_canonical_enqueue_trend(since: since, insights: insights)
      canonical_stats = audit_canonical_downstream(since: since, insights: insights)
      slo_stats = audit_slos(since: since, insights: insights)
      error_stats = audit_error_ledger(since: since, insights: insights)
      collector_online = audit_otel_collector(insights: insights)
      hold_stats = audit_blocked_assets(now: now, insights: insights)
      audit_scheduler_targets(insights: insights)

      ordered = insights.sort_by { |item| [SEVERITY_RANK.fetch(item[:severity], 9), item[:code]] }
      counts = ordered.each_with_object(Hash.new(0)) { |item, acc| acc[item[:severity]] += 1 }

      overall = if counts["critical"].positive?
        "attention_required"
      elsif counts["warn"].positive?
        "advisory"
      else
        "healthy"
      end

      {
        status: overall,
        audited_at: now.utc.iso8601,
        window_since: since.utc.iso8601,
        summary: {
          total_insights: ordered.size,
          critical_count: counts["critical"],
          warn_count: counts["warn"],
          info_count: counts["info"],
          open_boundary_pairs: open_pair_stats[:total],
          live_open_boundary_pairs: open_pair_stats[:live],
          terminal_open_boundary_pairs: open_pair_stats[:terminal_or_stale],
          stale_running_runs: stale_run_stats[:total],
          canonical_state: canonical_stats[:state],
          canonical_failed_sources: canonical_stats[:failed_sources].size,
          slo_policy_count: slo_stats[:policy_count],
          slo_breached_count: slo_stats[:breached_count],
          unresolved_background_errors: error_stats[:total],
          blocked_assets_count: hold_stats[:total],
          otel_collector_online: collector_online
        },
        insights: ordered
      }
    end

    # Lightweight synchronous summary safe for frequent /api/status polling.
    def status_pulse(stale_run_hours: 24, open_pair_minutes: 60)
      now = Time.current
      open_pair_ids = unclosed_pair_ids
      stale_running = PanoramicRun.where(run_class: "operational", status: "running")
        .where("started_at < ?", now - stale_run_hours.hours).count
      stale_open_pairs = if open_pair_ids.any?
        PanoramicBoundaryEvent.where(boundary_pair_id: open_pair_ids, boundary_role: "ingress")
          .where("observed_at < ?", now - open_pair_minutes.minutes)
          .distinct.count(:boundary_pair_id)
      else
        0
      end
      slo_evals = PanoramicSloEvaluation.where("window_ended_at >= ?", now - 1.hour)
      breached = slo_evals.where(state: "breached").distinct.count(:policy_id)
      canonical_failed = recent_failed_canonical_sources(since: now - 7.days).size
      recent_errors = PipelineError.unresolved.where.not("source LIKE ?", "%runner%")
        .where("last_seen_at >= ?", now - 24.hours).count

      {
        open_boundary_pairs: open_pair_ids.size,
        stale_open_boundary_pairs: stale_open_pairs,
        stale_running_runs: stale_running,
        recent_slo_breaches: breached,
        canonical_failed_sources: canonical_failed,
        unresolved_recent_errors: recent_errors,
        attention_needed: stale_open_pairs.positive? || stale_running.positive? || breached.positive? || canonical_failed.positive?
      }
    rescue StandardError
      { open_boundary_pairs: 0, stale_open_boundary_pairs: 0, stale_running_runs: 0,
        recent_slo_breaches: 0, canonical_failed_sources: 0, unresolved_recent_errors: 0,
        attention_needed: false }
    end

    private

    def unclosed_pair_ids
      return [] unless ActiveRecord::Base.connection.table_exists?("panoramic_boundary_events")

      PanoramicBoundaryEvent.where(boundary_role: "ingress")
        .where.not(boundary_pair_id: PanoramicBoundaryEvent.where(boundary_role: %w[egress error]).select(:boundary_pair_id))
        .distinct.pluck(:boundary_pair_id)
    end

    def audit_boundary_pairs(now:, open_pair_minutes:, insights:)
      pair_ids = unclosed_pair_ids
      return { total: 0, live: 0, terminal_or_stale: 0 } if pair_ids.empty?

      ingresses = PanoramicBoundaryEvent.includes(:panoramic_run)
        .where(boundary_pair_id: pair_ids, boundary_role: "ingress").to_a
      cutoff = now - open_pair_minutes.minutes

      stale_or_terminal = ingresses.select do |ev|
        TERMINAL_RUN_STATUSES.include?(ev.panoramic_run&.status) || ev.observed_at < cutoff
      end
      live_count = [ingresses.size - stale_or_terminal.size, 0].max

      if stale_or_terminal.any?
        flows = stale_or_terminal.filter_map(&:surface_flow_id).tally
        asset_ids = stale_or_terminal.filter_map { |ev| ev.panoramic_run&.media_asset_id }.uniq.first(10)
        insights << {
          severity: "warn",
          code: "unclosed_boundary_pairs",
          category: "boundary_integrity",
          title: "#{stale_or_terminal.size} unclosed ingress boundary pair(s)",
          summary: "Ingress boundary events lack paired egress or error closure across flows=#{flows.inspect} (assets: #{asset_ids.inspect}).",
          recommendation: "Preview closure with mp panoramic reconcile (or apply with --apply) after verifying the asset trail.",
          evidence: { flows: flows, media_asset_ids: asset_ids, sample_pair_ids: stale_or_terminal.first(5).map(&:boundary_pair_id) }
        }
      end

      { total: ingresses.size, live: live_count, terminal_or_stale: stale_or_terminal.size }
    end

    def audit_stale_running_runs(now:, stale_run_hours:, insights:)
      cutoff = now - stale_run_hours.hours
      scope = PanoramicRun.where(run_class: "operational", status: "running").where("started_at < ?", cutoff)
      total = scope.count
      return { total: 0, by_flow: {} } if total.zero?

      by_flow = scope.group(:flow_id).count
      newest = scope.maximum(:started_at)&.utc&.iso8601
      oldest = scope.minimum(:started_at)&.utc&.iso8601

      insights << {
        severity: "warn",
        code: "stale_running_runs",
        category: "run_lifecycle",
        title: "#{total} operational Panoramic run(s) stuck in running state (> #{stale_run_hours}h)",
        summary: "Orphaned running runs remain unclosed (#{by_flow.map { |k, v| "#{k}: #{v}" }.join(', ')}; newest #{newest}, oldest #{oldest}).",
        recommendation: "Preview cleanup with mp panoramic reconcile and apply with --apply to mark orphaned runs interrupted/canceled.",
        evidence: { by_flow: by_flow, newest_started_at: newest, oldest_started_at: oldest }
      }

      { total: total, by_flow: by_flow }
    end

    def audit_canonical_enqueue_trend(since:, insights:)
      base = PanoramicObservation.where(checkpoint_id: "transcription.canonical_enqueue")
      recent_cutoff = [since, 72.hours.ago].max
      recent_72h = base.where("observed_at >= ?", recent_cutoff).group(:outcome).count
      window = base.where("observed_at >= ?", since).group(:outcome).count
      prior = base.where("observed_at < ?", since).group(:outcome).count

      current_errors = recent_72h["error"].to_i
      current_degraded = recent_72h["degraded"].to_i
      current_exits = recent_72h["exit"].to_i
      window_errors = window["error"].to_i
      window_degraded = window["degraded"].to_i
      prior_errors = prior["error"].to_i

      if current_errors.positive? || window_errors.positive?
        insights << {
          severity: "warn",
          code: "canonical_enqueue_errors",
          category: "handoff",
          title: "#{[current_errors, window_errors].max} canonical transcription enqueue error(s) in current window",
          summary: "Last 72h: #{recent_72h.inspect}; window outcomes: #{window.inspect}.",
          recommendation: "Inspect zdots-brain / MediaSource UUID payload contract and recent job stderr logs.",
          evidence: { recent_72h_outcomes: recent_72h, window_outcomes: window, prior_outcomes: prior }
        }
      elsif current_degraded.positive?
        insights << {
          severity: "info",
          code: "canonical_enqueue_degraded",
          category: "handoff",
          title: "Canonical enqueue has #{current_degraded} degraded handoff(s) in last 72h",
          summary: "Zero enqueue errors over last 72h (#{current_exits} exits, #{current_degraded} degraded; #{prior_errors} historical errors).",
          recommendation: "Inspect zdots-brain / ztranscribe availability if degraded handoffs persist.",
          evidence: { recent_72h_outcomes: recent_72h, window_outcomes: window, prior_outcomes: prior }
        }
      elsif window_degraded.positive? || prior_errors.positive?
        insights << {
          severity: "ok",
          code: "canonical_enqueue_recovered",
          category: "handoff",
          title: "Canonical enqueue clean over last 72h (#{current_exits} exits, 0 degraded/error)",
          summary: "Earlier degraded/error events (#{window_degraded} earlier in window, #{prior_errors} historical) predate current recovery.",
          recommendation: "Filter calibration with --since #{recent_cutoff.utc.iso8601} for current baseline behavior.",
          evidence: { recent_72h_outcomes: recent_72h, window_outcomes: window, prior_outcomes: prior }
        }
      end
    end

    def audit_canonical_downstream(since:, insights:)
      default_flow = PanoramicFlowRegistry.default
      calibration = CanonicalTranscriptionStatusService.calibration(
        workflow_id: default_flow.workflow_id, flow_id: default_flow.flow_id,
        run_class: "operational", since: since
      )
      state = calibration["state"].to_s
      failed_sources = recent_failed_canonical_sources(since: since)

      if state == "unavailable"
        insights << {
          severity: "warn",
          code: "canonical_telemetry_unavailable",
          category: "downstream_ztranscribe",
          title: "Downstream ztranscribe calibration unavailable",
          summary: "Neither Context Engine HTTP API nor Ztranscribe database tables produced correlation telemetry.",
          recommendation: "Verify Context Engine connectivity or shared PostgreSQL credentials.",
          evidence: { canonical_state: state }
        }
      elsif failed_sources.any?
        summary_list = failed_sources.first(5).map { |src| "#{src[:source_id]} (#{src[:stage]}: #{src[:error]})" }.join("; ")
        insights << {
          severity: "warn",
          code: "canonical_downstream_failures",
          category: "downstream_ztranscribe",
          title: "#{failed_sources.size} correlated video(s) failed in downstream ztranscribe stages",
          summary: "Canonical ingest failures detected since #{since.utc.to_date}: #{summary_list}.",
          recommendation: "Inspect failed ztranscribe stage jobs/scripts (such as zdots-publish) and re-run publish/distill recovery.",
          evidence: { canonical_state: state, failed_sources: failed_sources }
        }
      end

      { state: state, failed_sources: failed_sources }
    end

    def recent_failed_canonical_sources(since:)
      return [] unless defined?(Ztranscribe::PanoramicCorrelation) && defined?(Ztranscribe::MediaSource)
      return [] unless Ztranscribe::Record.connection.data_source_exists?("panoramic_correlations")

      source_ids = Ztranscribe::PanoramicCorrelation.where("created_at >= ?", since).distinct.pluck(:media_source_id)
      return [] if source_ids.empty?

      Ztranscribe::MediaSource.includes(:pipeline_runs)
        .where(id: source_ids, ingest_status: "failed")
        .order(updated_at: :desc)
        .map do |source|
          failed_stage = source.pipeline_runs.select { |run| run.chunk_index.nil? && run.status == "failed" }
            .max_by { |run| run.updated_at || run.created_at }
          {
            source_id: source.source_id,
            title: source.title.to_s.truncate(72),
            stage: failed_stage&.stage || "unknown",
            error: failed_stage&.error_message.to_s.gsub(/\s+/, " ").strip.truncate(120)
          }
        end
    rescue StandardError
      []
    end

    def audit_slos(since:, insights:)
      policy_data = if File.exist?(PanoramicSloEvaluator::POLICY_PATH)
        YAML.safe_load_file(PanoramicSloEvaluator::POLICY_PATH, aliases: false).deep_stringify_keys
      else
        {}
      end
      policies = Array(policy_data["policies"])
      recent_evals = PanoramicSloEvaluation.where("window_ended_at >= ?", since).order(window_ended_at: :desc)
      latest_by_policy = recent_evals.each_with_object({}) { |ev, acc| acc[ev.policy_id] ||= ev }
      breached = latest_by_policy.values.select { |ev| ev.state == "breached" }

      if policies.empty?
        insights << {
          severity: "warn",
          code: "slo_policies_empty",
          category: "slo",
          title: "No Panoramic SLO policies configured",
          summary: "PanoramicSloEvaluationJob runs on schedule, but config/panoramic_slo_policies.yml has 0 policies.",
          recommendation: "Define calibration-mode baseline policies in config/panoramic_slo_policies.yml and run mp panoramic evaluate-slos.",
          evidence: { mode: policy_data["mode"] || "calibration", policy_count: 0 }
        }
      elsif breached.any?
        insights << {
          severity: "critical",
          code: "slo_breached",
          category: "slo",
          title: "#{breached.size} Panoramic SLO policy breach(es) detected",
          summary: breached.map { |ev| "#{ev.policy_id}: observed #{ev.observed_value} vs target #{ev.target_value}" }.join("; "),
          recommendation: "Inspect failing checkpoint distributions with mp panoramic calibrate and recent /panoramic trails.",
          evidence: { breached_policies: breached.map { |ev| ev.slice(:policy_id, :checkpoint_id, :observed_value, :target_value, :sample_count) } }
        }
      elsif latest_by_policy.empty?
        insights << {
          severity: "info",
          code: "slo_evaluation_pending",
          category: "slo",
          title: "#{policies.size} SLO policy/policies configured; awaiting first evaluation window",
          summary: "Policy mode is #{policy_data['mode'] || 'calibration'}, with no persisted evaluations in the current window.",
          recommendation: "Run mp panoramic evaluate-slos or wait for the 5-minute scheduler pass.",
          evidence: { mode: policy_data["mode"], policy_count: policies.size }
        }
      end

      { policy_count: policies.size, evaluated_count: latest_by_policy.size, breached_count: breached.size }
    end

    def audit_error_ledger(since:, insights:)
      unresolved = PipelineError.unresolved.where.not("source LIKE ?", "%runner%").order(last_seen_at: :desc).to_a
      return { total: 0, recent: 0 } if unresolved.empty?

      active_cutoff = 6.hours.ago
      recent_cutoff = [since, 24.hours.ago].max
      firing_now = unresolved.select { |err| err.last_seen_at && err.last_seen_at >= active_cutoff }
      quiescent_recent = unresolved.select { |err| err.last_seen_at && err.last_seen_at < active_cutoff && err.last_seen_at >= recent_cutoff }
      historical = unresolved - firing_now - quiescent_recent

      if firing_now.any?
        details = firing_now.first(4).map { |err| "##{err.id} #{err.exception_class} (#{err.occurrences_count}x, last #{err.last_seen_at.utc.strftime('%H:%M UTC')})" }.join("; ")
        insights << {
          severity: "warn",
          code: "unresolved_active_errors",
          category: "errors",
          title: "#{firing_now.size} unresolved background PipelineError(s) active within 6h",
          summary: "Firing errors: #{details}.#{quiescent_recent.any? || historical.any? ? " Plus #{quiescent_recent.size + historical.size} quiescent/older unresolved error(s)." : ''}",
          recommendation: "Inspect /errors and latest logs immediately for actively recurring faults.",
          evidence: { active_error_ids: firing_now.map(&:id), quiescent_error_ids: quiescent_recent.map(&:id), older_error_count: historical.size }
        }
      else
        quiescent = quiescent_recent + historical
        summary_details = quiescent.first(3).map { |err| "##{err.id} #{err.exception_class} (#{err.occurrences_count}x, last #{err.last_seen_at&.utc&.strftime('%Y-%m-%d %H:%M UTC')})" }.join("; ")
        insights << {
          severity: "info",
          code: "unresolved_quiescent_errors",
          category: "errors",
          title: "0 active errors in last 6h; #{quiescent.size} quiescent unresolved error(s) in ledger",
          summary: "Top quiescent entries: #{summary_details}.",
          recommendation: "Resolve verified fixed/post-restart errors in /errors to keep ledger noise near zero.",
          evidence: { quiescent_error_ids: quiescent_recent.map(&:id), older_error_ids: historical.map(&:id) }
        }
      end

      { total: unresolved.size, recent: firing_now.size }
    end

    def audit_otel_collector(insights:)
      online = PipelineStatusService.send(:otel_collector_online?)
      unless online
        insights << {
          severity: "warn",
          code: "otel_collector_offline",
          category: "telemetry",
          title: "OpenTelemetry collector offline",
          summary: "OTLP endpoint #{PipelineConfigService.otel_endpoint} did not respond.",
          recommendation: "Check zdots otel-collector daemon via zdots-ctl status so traces reach Jaeger and PostgreSQL.",
          evidence: { endpoint: PipelineConfigService.otel_endpoint }
        }
      end
      online
    end

    def audit_blocked_assets(now:, insights:)
      blocked = MediaAsset.includes(:media_target).where(status: "blocked").order(:updated_at).to_a
      return { total: 0 } if blocked.empty?

      oldest_hours = ((now - blocked.first.updated_at) / 3600.0).round(1)
      severity = oldest_hours >= 72.0 ? "warn" : "info"
      insights << {
        severity: severity,
        code: "blocked_review_holds",
        category: "editorial_holds",
        title: "#{blocked.size} blocked asset(s) awaiting operator review (oldest #{oldest_hours}h)",
        summary: blocked.map { |a| "##{a.id} (#{a.media_target&.slug}): #{a.title.to_s.truncate(50)}" }.join("; "),
        recommendation: "Review profanity/editorial holds in Cockpit (/media_assets) or release verified assets.",
        evidence: { asset_ids: blocked.map(&:id), oldest_hold_hours: oldest_hours }
      }
      { total: blocked.size }
    end

    def audit_scheduler_targets(insights:)
      config_audit = PanoramicSequenceSchedulerVerifier.audit_configuration
      fallback_targets = Array(config_audit[:unconfigured_targets_falling_back])
      return if fallback_targets.empty?

      insights << {
        severity: "info",
        code: "scheduler_unconfigured_fallback_targets",
        category: "scheduler",
        title: "#{fallback_targets.size} non-test target(s) use round-robin fallback order",
        summary: "Targets #{fallback_targets.join(', ')} are active in DB but absent from scheduling.playlist_sequence in config/pipeline_stages.yml.",
        recommendation: "Confirm fallback tail priority is intentional or add explicit slot placement if autonomous series queues are activated.",
        evidence: { fallback_targets: fallback_targets, configured_sequence: config_audit[:configured_sequence] }
      }
    end
  end
end
