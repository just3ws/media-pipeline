# frozen_string_literal: true

class PanoramicFlowPillar
  INTERSECTION_HUBS = [
    {
      hub_id: "hub_maildir_queues",
      name: "Maildir Lifecycle Directories & FileProvider",
      uri_pattern: "maildir://<target_slug>/<queue>",
      participating_flows: %w[
        staging-promotion.v1 intake-scan.v1 media-hydration.v1 media-enrichment.v1
        youtube-publication.v1 editorial-governance.v1 lifecycle-control.v1
        episode-synthesis.v1 clip-montage.v1 drive-workspace-sync.v1
      ]
    },
    {
      hub_id: "hub_media_assets_aasm",
      name: "PostgreSQL media_assets AASM & editorial_reviews",
      uri_pattern: "pg://media_assets/<id>",
      participating_flows: %w[
        staging-promotion.v1 intake-scan.v1 media-hydration.v1 media-enrichment.v1
        publish-dispatch.v1 youtube-publication.v1 editorial-governance.v1
        lifecycle-control.v1 clip-montage.v1 drift-reconciliation.v1 drive-workspace-sync.v1
      ]
    },
    {
      hub_id: "hub_solid_queue_wip",
      name: "Solid Queue Lane Locks (WIP=1) & Round-Robin Ring",
      uri_pattern: "solid_queue://<queue_name>/<job_class>",
      participating_flows: %w[
        staging-promotion.v1 intake-scan.v1 media-hydration.v1 media-enrichment.v1
        publish-dispatch.v1 youtube-publication.v1 editorial-governance.v1 lifecycle-control.v1
      ]
    },
    {
      hub_id: "hub_youtube_quota_ledger",
      name: "YouTube Daily Quota Budget (10,000u)",
      uri_pattern: "youtube://quota_ledger",
      participating_flows: %w[
        publish-dispatch.v1 youtube-publication.v1 editorial-governance.v1
        lifecycle-control.v1 youtube-datalake-sync.v1 drift-reconciliation.v1 ephemerality-sweep.v1
      ]
    },
    {
      hub_id: "hub_ecosystem_sinks",
      name: "Portfolio Site, Context Engine (:7010), and Patreon Drafts",
      uri_pattern: "git://just3ws.github.io | subprocess://ztranscribe | storage://patreon",
      participating_flows: %w[
        media-enrichment.v1 youtube-publication.v1 editorial-governance.v1
        lifecycle-control.v1 ztranscribe.v1 episode-synthesis.v1
        drift-reconciliation.v1 activity-reporting.v1
      ]
    }
  ].freeze

  FLOW_CATALOG = [
    {
      flow_id: "staging-promotion.v1",
      parent_contract_id: "media-publication.v3",
      domain: "media_conveyor",
      name: "Staging Airlock Promotion",
      jobs: [],
      routes: %w[operations#enqueue_staged operations#enqueue_all_staged admin/operations#stage_drive],
      graphql_mutations: [],
      mcp_tools: [],
      cli_commands: %w[mp-drive],
      path: %w[staged_inspect duplicate_copy_prune maildir_move_hydrating enqueue_hydrate_job],
      ingress_uris: %w[http://POST/operations/enqueue_staged maildir://<target>/staged],
      egress_uris: %w[solid_queue://media_hydrate/HydrateMediaAssetJob maildir://<target>/hydrating],
      error_uris: %w[http://422/operations/enqueue_staged maildir://<target>/staged],
      hubs: %w[hub_maildir_queues hub_media_assets_aasm hub_solid_queue_wip]
    },
    {
      flow_id: "intake-scan.v1",
      parent_contract_id: "media-publication.v3",
      domain: "media_conveyor",
      name: "Pending Queue Scan & Corrupt Quarantine",
      jobs: %w[ScanIntakeQueuesJob],
      routes: %w[operations#scan admin/operations#sweep_corrupt],
      graphql_mutations: %w[triggerScan],
      mcp_tools: %w[media_pipeline_trigger_scan],
      cli_commands: %w[mp-scan mp-corrupt],
      path: %w[unblock_expired_quota corrupt_sweep wip_and_disk_check stability_probe enqueue_hydrate_job],
      ingress_uris: %w[cron://recurring/scan_intake_queues http://POST/operations/scan maildir://<target>/pending],
      egress_uris: %w[solid_queue://media_hydrate/HydrateMediaAssetJob],
      error_uris: %w[maildir://<target>/corrupt pg://pipeline_error_occurrences],
      hubs: %w[hub_maildir_queues hub_media_assets_aasm hub_solid_queue_wip]
    },
    {
      flow_id: "media-hydration.v1",
      parent_contract_id: "media-publication.v3",
      domain: "media_conveyor",
      name: "Cloud FileProvider Hydration & Content Identity",
      jobs: %w[HydrateMediaAssetJob],
      routes: [],
      graphql_mutations: [],
      mcp_tools: [],
      cli_commands: [],
      path: %w[coordinated_copy ffprobe_verify sha256_identity maildir_move_pending enqueue_enrich_job],
      ingress_uris: %w[solid_queue://media_hydrate/HydrateMediaAssetJob maildir://<target>/hydrating],
      egress_uris: %w[solid_queue://media_processing/EnrichMediaAssetJob maildir://<target>/pending],
      error_uris: %w[maildir://<target>/failed/.error.log maildir://<target>/duplicates pg://pipeline_error_occurrences],
      hubs: %w[hub_maildir_queues hub_media_assets_aasm hub_solid_queue_wip]
    },
    {
      flow_id: "media-enrichment.v1",
      parent_contract_id: "media-publication.v3",
      domain: "media_conveyor",
      name: "Local Enrichment, Fast STT & Policy Gates",
      jobs: %w[EnrichMediaAssetJob ProcessMediaAssetJob],
      routes: [],
      graphql_mutations: [],
      mcp_tools: [],
      cli_commands: %w[mp-classify mp-sentiment],
      path: %w[stage_enrich exif_extract audio_extract ztranscribe_path_a profanity_detection confidence_gate editorial_profanity_review metadata_and_sentiment av_auto_grade pgvector_index policy_gates],
      ingress_uris: %w[solid_queue://media_processing/EnrichMediaAssetJob maildir://<target>/processing],
      egress_uris: %w[maildir://<target>/enriched solid_queue://default/PublishDispatchJob],
      error_uris: %w[maildir://<target>/blocked maildir://<target>/failed/.error.log solid_queue://retry_exhausted/EnrichMediaAssetJob],
      hubs: %w[hub_maildir_queues hub_media_assets_aasm hub_solid_queue_wip hub_ecosystem_sinks]
    },
    {
      flow_id: "publish-dispatch.v1",
      parent_contract_id: "media-publication.v3",
      domain: "media_conveyor",
      name: "Round-Robin Priority Ring Publish Dispatch",
      jobs: %w[PublishDispatchJob],
      routes: %w[admin/operations#publish_next],
      graphql_mutations: [],
      mcp_tools: [],
      cli_commands: %w[mp-quota],
      path: %w[unblock_quota reconcile_orphaned_publishes wip_check round_robin_ring_eval quota_preflight enqueue_publish_job],
      ingress_uris: %w[cron://recurring/publish_dispatch solid_queue://default/PublishDispatchJob],
      egress_uris: %w[solid_queue://media_publish/PublishMediaAssetJob storage://state/publish_round_robin],
      error_uris: %w[youtube://quota_ledger pg://media_assets/failed],
      hubs: %w[hub_media_assets_aasm hub_solid_queue_wip hub_youtube_quota_ledger]
    },
    {
      flow_id: "youtube-publication.v1",
      parent_contract_id: "media-publication.v3",
      domain: "media_conveyor",
      name: "YouTube Upload, Archive Eviction & Site Sync",
      jobs: %w[PublishMediaAssetJob],
      routes: [],
      graphql_mutations: [],
      mcp_tools: [],
      cli_commands: [],
      path: %w[guard_check quota_gate field_audio_condition youtube_resumable_upload captions_and_playlist archive_and_evict site_sync canonical_stt_handoff post_publish_hooks],
      ingress_uris: %w[solid_queue://media_publish/PublishMediaAssetJob maildir://<target>/enriched],
      egress_uris: %w[youtube://videos.insert maildir://<target>/processed git://just3ws.github.io/_data/video_assets.yml],
      error_uris: %w[maildir://<target>/failed/.error.log maildir://<target>/blocked youtube://quota_ledger solid_queue://retry_exhausted/PublishMediaAssetJob],
      hubs: %w[hub_maildir_queues hub_media_assets_aasm hub_solid_queue_wip hub_youtube_quota_ledger hub_ecosystem_sinks]
    },
    {
      flow_id: "editorial-governance.v1",
      parent_contract_id: "media-publication.v3",
      domain: "media_conveyor",
      name: "Editorial Review Clearance, Overrides & Live Metadata Sync",
      jobs: %w[PrePublishMetadataSweepJob],
      routes: %w[
        media_assets#update media_assets#complete_editorial_review media_assets#mike_said_so_override
        media_assets#bypass_publication_guard media_assets#propagate media_assets#set_privacy
        media_assets#toggle_evergreen media_assets#sync_captions media_assets#sync_playlist
        media_assets#verify_sync media_assets#refresh_stats media_assets#refresh_screencaps media_assets#reveal_source
      ],
      graphql_mutations: %w[updateMediaAsset],
      mcp_tools: [],
      cli_commands: %w[mp-review mp-titles mp-metadata],
      path: %w[validate_editorial_checks persist_review_or_override release_blocked_to_enriched propagate_youtube_and_site],
      ingress_uris: %w[http://POST/media_assets/:id/complete_editorial_review graphql://mutation/updateMediaAsset],
      egress_uris: %w[maildir://<target>/enriched solid_queue://default/PublishDispatchJob youtube://videos.update],
      error_uris: %w[maildir://<target>/blocked pg://pipeline_error_occurrences],
      hubs: %w[hub_maildir_queues hub_media_assets_aasm hub_solid_queue_wip hub_youtube_quota_ledger hub_ecosystem_sinks]
    },
    {
      flow_id: "lifecycle-control.v1",
      parent_contract_id: "media-publication.v3",
      domain: "media_conveyor",
      name: "Operator Cancellation, Duplicate Linking & Queue Recovery",
      jobs: [],
      routes: %w[
        media_assets#cancel media_assets#complete_cancel_after_upload media_assets#restore
        media_assets#mark_duplicate media_assets#reprocess media_assets#recover_interruption
        operations#requeue operations#requeue_all_failed operations#pause operations#resume
      ],
      graphql_mutations: %w[retryAsset],
      mcp_tools: %w[media_pipeline_retry_asset],
      cli_commands: %w[mp-retry mp-recover mp-reconcile mp-resume mp-duplicates mp-supersede],
      path: %w[acquire_asset_lock mutate_lifecycle_state transition_maildir_queue dispatch_recovery_lane],
      ingress_uris: %w[http://POST/media_assets/:id/cancel http://POST/operations/requeue/:id graphql://mutation/retryAsset mcp://tool/media_pipeline_retry_asset],
      egress_uris: %w[maildir://<target>/canceled maildir://<target>/duplicates solid_queue://media_hydrate/HydrateMediaAssetJob],
      error_uris: %w[maildir://<target>/blocked pg://pipeline_error_occurrences],
      hubs: %w[hub_maildir_queues hub_media_assets_aasm hub_solid_queue_wip hub_youtube_quota_ledger hub_ecosystem_sinks]
    },
    {
      flow_id: "ztranscribe.v1",
      parent_contract_id: "ztranscribe.v1",
      domain: "transcription",
      name: "ztranscribe Metal GPU STT & Canonical Distillation Subprocess",
      jobs: [],
      routes: [],
      graphql_mutations: [],
      mcp_tools: [],
      cli_commands: [],
      path: %w[input_routing whisper_metal_raw confidence_gate lexical_clean_boundaries llm_distill_and_pgvector],
      ingress_uris: %w[subprocess://ztranscribe/path_a_wav subprocess://ztranscribe/path_b_canonical],
      egress_uris: %w[subprocess://ztranscribe/fast_complete subprocess://ztranscribe/canonical_complete],
      error_uris: %w[subprocess://ztranscribe/stt_error subprocess://zdots-brain/ingest-media pg://pipeline_error_occurrences],
      hubs: %w[hub_ecosystem_sinks]
    },
    {
      flow_id: "cockpit-transcription.v1",
      parent_contract_id: "ztranscribe.v1",
      domain: "transcription",
      name: "Standalone Cockpit & Engine Transcription",
      jobs: %w[TranscribeMediaJob],
      routes: %w[transcriptions#create transcriptions#update transcriptions#preflight],
      graphql_mutations: [],
      mcp_tools: [],
      cli_commands: [],
      path: %w[validate_source stage_scratch execute_ztranscribe persist_transcript_artifacts],
      ingress_uris: %w[http://POST/transcriptions solid_queue://default/TranscribeMediaJob],
      egress_uris: %w[pg://transcription_jobs/completed],
      error_uris: %w[pg://transcription_jobs/failed pg://pipeline_error_occurrences],
      hubs: %w[hub_ecosystem_sinks]
    },
    {
      flow_id: "episode-synthesis.v1",
      parent_contract_id: nil,
      domain: "content_synthesis",
      name: "Ramblin' & AImblin' Autonomous Episode Cycle",
      jobs: %w[EpisodeDailyCycleJob],
      routes: %w[
        episode_sources#review episode_sources#retrieve episode_sources#add_code_file episode_sources#content_review
        episode_workbench#create episode_workbench#review episode_workbench#create_package
        episode_workbench#review_package episode_workbench#revise_package
      ],
      graphql_mutations: [],
      mcp_tools: [],
      cli_commands: %w[
        mp-episode-catalog-refresh mp-episode-artifact-screen mp-episode-package-validate
        mp-episode-narrate mp-episode-render mp-episode-render-review mp-episode-auto-render-review
        mp-episode-pair-check mp-episode-handoff
      ],
      path: %w[draw_public_sources surface_privacy_scan research_draft package_article_and_script neural_tts_narrate render_master stage_bundle],
      ingress_uris: %w[cron://recurring/ramblin_aimblin_episode_cycle http://POST/episode_workbench/research],
      egress_uris: %w[maildir://ramblin-amblin/staged storage://episode-daily-cycles/completed],
      error_uris: %w[storage://episode-daily-cycles/held pg://pipeline_error_occurrences],
      hubs: %w[hub_maildir_queues hub_ecosystem_sinks]
    },
    {
      flow_id: "clip-montage.v1",
      parent_contract_id: nil,
      domain: "content_synthesis",
      name: "Vertical Short Clip Montage Discovery & Extraction",
      jobs: %w[ClipMontageExtractJob],
      routes: [],
      graphql_mutations: [],
      mcp_tools: [],
      cli_commands: %w[mp-clip-montage],
      path: %w[discover_public_vtts select_alternating_manifest render_vertical_short stage_and_promote],
      ingress_uris: %w[cron://recurring/clip_montage_extract_cycle storage://clip_montages/queue],
      egress_uris: %w[maildir://<target>/staged storage://clip_montages/completed],
      error_uris: %w[storage://clip_montages/held pg://pipeline_error_occurrences],
      hubs: %w[hub_maildir_queues hub_media_assets_aasm]
    },
    {
      flow_id: "youtube-datalake-sync.v1",
      parent_contract_id: nil,
      domain: "datalake_and_ops",
      name: "Sovereign YouTube Datalake Sync & Snapshots",
      jobs: %w[YoutubeDatalakeSyncJob],
      routes: %w[operations#sync_datalake],
      graphql_mutations: [],
      mcp_tools: [],
      cli_commands: %w[mp-datalake mp-youtube],
      path: %w[quota_reserve_guard fetch_playlists_and_videos upsert_youtube_videos record_daily_snapshots],
      ingress_uris: %w[cron://recurring/youtube_datalake_sync http://POST/operations/sync_datalake],
      egress_uris: %w[pg://youtube_videos pg://youtube_video_snapshots],
      error_uris: %w[youtube://quota_ledger pg://pipeline_error_occurrences],
      hubs: %w[hub_youtube_quota_ledger]
    },
    {
      flow_id: "drift-reconciliation.v1",
      parent_contract_id: nil,
      domain: "datalake_and_ops",
      name: "YouTube, Target & Portfolio Metadata Drift Reconciliation",
      jobs: %w[YoutubeMetadataDriftBatchJob SiteVideoMetadataSyncJob YoutubeEmbeddableBackfillJob ValidateSyncStateJob],
      routes: %w[operations#sync_targets operations#verify_all_sync],
      graphql_mutations: %w[syncTargets],
      mcp_tools: [],
      cli_commands: %w[mp-sync mp-playlists mp-pechakucha-pull mp-ugtastic-recover],
      path: %w[load_canonical_targets diff_catalog_and_remote reconcile_metadata_and_site],
      ingress_uris: %w[cron://recurring/youtube_metadata_drift_batch http://POST/operations/sync_targets graphql://mutation/syncTargets],
      egress_uris: %w[pg://media_targets youtube://videos.update git://just3ws.github.io],
      error_uris: %w[youtube://quota_ledger pg://pipeline_error_occurrences],
      hubs: %w[hub_media_assets_aasm hub_youtube_quota_ledger hub_ecosystem_sinks]
    },
    {
      flow_id: "ephemerality-sweep.v1",
      parent_contract_id: nil,
      domain: "datalake_and_ops",
      name: "Digital Ephemerality Horizon & Playlist Deduplication Sweep",
      jobs: %w[EphemeralitySweepJob],
      routes: %w[admin/operations#sweep_ephemerality],
      graphql_mutations: [],
      mcp_tools: [],
      cli_commands: [],
      path: %w[evaluate_horizon_targets transition_expired_privacy deduplicate_playlist_items],
      ingress_uris: %w[cron://recurring/ephemerality_sweep http://POST/admin/operations/sweep_ephemerality],
      egress_uris: %w[youtube://videos.update youtube://playlistItems],
      error_uris: %w[youtube://quota_ledger pg://pipeline_error_occurrences],
      hubs: %w[hub_youtube_quota_ledger]
    },
    {
      flow_id: "drive-workspace-sync.v1",
      parent_contract_id: nil,
      domain: "datalake_and_ops",
      name: "Google Drive Workspace Reconciliation & SSD Eviction",
      jobs: %w[GoogleDriveWorkspaceSyncJob],
      routes: [],
      graphql_mutations: [],
      mcp_tools: [],
      cli_commands: %w[mp-sync-drive],
      path: %w[reconcile_queue_placements refresh_companion_cards render_mobile_cockpit evict_settled_blocks],
      ingress_uris: %w[cron://recurring/google_drive_workspace_sync cli://mp/sync-drive],
      egress_uris: %w[maildir://just3ws-mike/index],
      error_uris: %w[pg://pipeline_error_occurrences],
      hubs: %w[hub_maildir_queues hub_media_assets_aasm]
    },
    {
      flow_id: "activity-reporting.v1",
      parent_contract_id: nil,
      domain: "datalake_and_ops",
      name: "Daily/Weekly Activity Reports & Patreon Digests",
      jobs: %w[DailyActivityReportJob PatreonActivityDigestJob],
      routes: %w[operations#generate_report reports#generate reports#mark_patreon_published reports#destroy],
      graphql_mutations: [],
      mcp_tools: [],
      cli_commands: %w[mp-report mp-export],
      path: %w[aggregate_window_telemetry persist_daily_activity_report stage_patreon_digest],
      ingress_uris: %w[cron://recurring/daily_activity_report http://POST/operations/generate_report],
      egress_uris: %w[pg://daily_activity_reports storage://patreon/posts],
      error_uris: %w[pg://pipeline_error_occurrences],
      hubs: %w[hub_ecosystem_sinks]
    },
    {
      flow_id: "platform-hygiene.v1",
      parent_contract_id: nil,
      domain: "datalake_and_ops",
      name: "SLO Evaluation, Vector Indexing, Backups & Error Resolution",
      jobs: %w[PanoramicSloEvaluationJob IndexMediaAssetsJob AhoyRetentionJob MaintenanceVacuumJob],
      routes: %w[
        errors#resolve errors#reopen admin/operations#clear_failed_jobs
        admin/operations#rotate_logs admin/operations#run_doctor
      ],
      graphql_mutations: [],
      mcp_tools: [],
      cli_commands: %w[mp-backup mp-errors mp-service],
      path: %w[evaluate_policies_or_maintenance persist_hygiene_state],
      ingress_uris: %w[cron://recurring/panoramic_slo_evaluation http://POST/errors/:id/resolve],
      egress_uris: %w[pg://panoramic_slo_evaluations pg://pipeline_errors],
      error_uris: %w[pg://pipeline_error_occurrences],
      hubs: []
    }
  ].freeze

  MCP_WRITE_TOOLS = %w[media_pipeline_trigger_scan media_pipeline_retry_asset].freeze
  HOLD_BOUNDARY_URIS = {
    "staging-promotion.v1" => %w[maildir://<target>/staged],
    "intake-scan.v1" => %w[maildir://<target>/pending maildir://<target>/corrupt],
    "media-hydration.v1" => %w[maildir://<target>/hydrating maildir://<target>/duplicates],
    "media-enrichment.v1" => %w[maildir://<target>/blocked maildir://<target>/enriched],
    "publish-dispatch.v1" => %w[youtube://quota_ledger],
    "youtube-publication.v1" => %w[maildir://<target>/blocked youtube://quota_ledger],
    "editorial-governance.v1" => %w[maildir://<target>/blocked],
    "lifecycle-control.v1" => %w[maildir://<target>/canceled maildir://<target>/duplicates],
    "ztranscribe.v1" => %w[subprocess://ztranscribe/stt_error subprocess://zdots-brain/ingest-media],
    "cockpit-transcription.v1" => %w[pg://transcription_jobs/failed],
    "episode-synthesis.v1" => %w[storage://episode-daily-cycles/held],
    "clip-montage.v1" => %w[storage://clip_montages/held],
    "youtube-datalake-sync.v1" => %w[youtube://quota_ledger],
    "drift-reconciliation.v1" => %w[youtube://quota_ledger],
    "ephemerality-sweep.v1" => %w[youtube://quota_ledger],
    "drive-workspace-sync.v1" => %w[maildir://<target>/blocked],
    "activity-reporting.v1" => %w[storage://patreon/held],
    "platform-hygiene.v1" => %w[pg://pipeline_errors]
  }.freeze

  class << self
    def flow_for_job(job_class_name)
      FLOW_CATALOG.find { |f| f[:jobs].include?(job_class_name.to_s) }
    end

    def flow_for_route(controller_path, action_name)
      key = "#{controller_path}##{action_name}"
      FLOW_CATALOG.find { |f| f[:routes].include?(key) }
    end

    def flow_for_graphql_mutation(field_name)
      FLOW_CATALOG.find { |f| f[:graphql_mutations].include?(field_name.to_s) }
    end

    def flow_for_mcp_tool(tool_name)
      FLOW_CATALOG.find { |f| f[:mcp_tools].include?(tool_name.to_s) }
    end

    def with_pillar(surface:, boundary_uri:, flow_id: nil, actor_kind: "operator", trigger: nil, run_id: nil,
      success_predicate: nil)
      ingress_id = SecureRandom.uuid
      safe_uri = PanoramicTrailService.sanitize_boundary_uri(boundary_uri)
      safe_uri ||= "pg://panoramic_boundary_events/unresolved"
      run_id ||= Thread.current[:panoramic_process_context]&.dig(:run_id)
      run_id = nil if run_id.present? && !PanoramicRun.exists?(id: run_id)
      previous_pillar = Thread.current[:panoramic_pillar_context]
      previous_process = Thread.current[:panoramic_process_context]
      pillar = {
        "pillar_ingress_id" => ingress_id,
        "surface" => surface.to_s,
        "boundary_uri" => safe_uri,
        "flow_id" => flow_id,
        "actor_kind" => actor_kind.to_s,
        "trigger" => (trigger || surface).to_s,
        "run_id" => run_id
      }.compact
      Thread.current[:panoramic_pillar_context] = pillar
      Thread.current[:panoramic_process_context] = nil
      stamp_active_span(pillar)
      record_boundary_event!(pillar, boundary_role: "ingress", event_uuid: ingress_id, outcome: "entry")
      begin
        result = yield pillar
      rescue StandardError => error
        record_boundary_event!(pillar, boundary_role: "error", outcome: "failed",
          error_type: error.class.name, causation_id: ingress_id)
        raise
      rescue SignalException => signal
        record_boundary_event!(pillar, boundary_role: "error", outcome: "interrupted",
          error_type: signal.class.name, causation_id: ingress_id)
        raise
      end
      successful = success_predicate ? success_predicate.call(result) : true
      if successful
        record_boundary_event!(pillar, boundary_role: "egress", outcome: "completed", causation_id: ingress_id)
      else
        record_boundary_event!(pillar, boundary_role: "error", outcome: "failed",
          error_type: "ProcessOutcomeFailed", causation_id: ingress_id)
      end
      result
    ensure
      Thread.current[:panoramic_pillar_context] = previous_pillar
      Thread.current[:panoramic_process_context] = previous_process
    end

    def current_pillar
      Thread.current[:panoramic_pillar_context]&.dup || {}
    end

    def record_boundary_event!(pillar, boundary_role:, event_uuid: SecureRandom.uuid, outcome:, error_type: nil, causation_id: nil)
      PanoramicBoundaryEvent.create!(
        event_uuid: event_uuid,
        boundary_pair_id: pillar.fetch("pillar_ingress_id"),
        panoramic_run_id: pillar["run_id"] || Thread.current[:panoramic_process_context]&.dig(:run_id),
        boundary_role: boundary_role,
        surface_flow_id: pillar["flow_id"],
        surface: pillar.fetch("surface"),
        boundary_uri: pillar.fetch("boundary_uri"),
        trigger: pillar.fetch("trigger"),
        actor_kind: pillar.fetch("actor_kind"),
        outcome: outcome,
        error_type: error_type,
        causation_id: causation_id,
        observed_at: Time.current
      )
    rescue StandardError => error
      Rails.logger.error("Panoramic boundary evidence persistence failed (#{error.class}).")
      raise PanoramicTrailService::EvidencePersistenceError,
        "Panoramic boundary evidence could not be persisted", cause: error
    end

    def census
      Rails.application.eager_load! unless Rails.application.config.eager_load
      job_names = discover_application_jobs
      mapped_jobs = FLOW_CATALOG.flat_map { |f| f[:jobs] }.uniq
      mutating_routes = discover_mutating_routes
      mapped_routes = FLOW_CATALOG.flat_map { |f| f[:routes] }.uniq
      gql_mutations = discover_graphql_mutations
      mapped_gql = FLOW_CATALOG.flat_map { |f| f[:graphql_mutations] }.uniq

      unmapped = {
        jobs: (job_names - mapped_jobs).sort,
        routes: (mutating_routes - mapped_routes).sort,
        graphql_mutations: (gql_mutations - mapped_gql).sort,
        mcp_write_tools: (MCP_WRITE_TOOLS - FLOW_CATALOG.flat_map { |f| f[:mcp_tools] }).sort
      }

      {
        discrete_flow_count: FLOW_CATALOG.size,
        domains: FLOW_CATALOG.group_by { |f| f[:domain] }.transform_values(&:size),
        intersection_hub_count: INTERSECTION_HUBS.size,
        coverage: {
          complete: unmapped.values.all?(&:empty?),
          discovered_jobs: job_names.size,
          discovered_mutating_routes: mutating_routes.size,
          discovered_graphql_mutations: gql_mutations.size,
          discovered_mcp_write_tools: MCP_WRITE_TOOLS.size,
          unmapped: unmapped
        },
        observed_boundary_stats: observed_boundary_stats,
        evidence_matrix: evidence_matrix,
        intersection_hubs: INTERSECTION_HUBS,
        flows: FLOW_CATALOG
      }
    end

    private

    def stamp_active_span(pillar)
      return unless defined?(OpenTelemetry)

      span = OpenTelemetry::Trace.current_span
      return unless span&.context&.valid?

      attrs = {
        "pv.surface" => pillar["surface"],
        "pv.surface_flow_id" => pillar["flow_id"],
        "pv.pillar.ingress_id" => pillar["pillar_ingress_id"],
        "pv.boundary_uri" => pillar["boundary_uri"],
        "pv.pillar.flow_id" => pillar["flow_id"]
      }.compact
      span.add_attributes(attrs)
    rescue StandardError
      nil
    end

    def discover_application_jobs
      ApplicationJob.descendants
        .map(&:name)
        .compact
        .reject { |n| n.start_with?("Ztranscribe::", "SolidQueue::", "ActionMailer::", "Turbo::") }
        .uniq
        .sort
    end

    def discover_mutating_routes
      Rails.application.routes.routes.filter_map do |route|
        verb = route.verb.to_s
        next unless verb.match?(/POST|PATCH|PUT|DELETE/)

        ctrl = route.defaults[:controller].to_s
        act = route.defaults[:action].to_s
        next if ctrl.blank? || act.blank?
        next if ctrl.start_with?("rails/", "turbo/", "active_storage/", "graphql", "intelligence")

        "#{ctrl}##{act}"
      end.uniq.sort
    end

    def discover_graphql_mutations
      return [] unless defined?(Types::MutationType)

      Types::MutationType.fields.keys.sort
    end

    def observed_boundary_stats
      return {} unless ActiveRecord::Base.connection.table_exists?("panoramic_observations")

      {
        observations_by_role: PanoramicObservation.where.not(boundary_role: nil).group(:boundary_role).count,
        paired_egress_or_error_count: PanoramicObservation.where.not(paired_ingress_id: nil).count,
        causal_handoff_links_count: PanoramicObservation.where.not(causation_id: nil).count,
        subprocess_child_runs_count: PanoramicRun.where.not(parent_run_id: nil).count,
        error_occurrences_count: PipelineErrorOccurrence.count
      }
    rescue StandardError
      {}
    end

    def evidence_matrix
      return { state: "unavailable", flows: [] } unless ActiveRecord::Base.connection.table_exists?("panoramic_boundary_events")

      boundary_counts = PanoramicBoundaryEvent.group(:surface_flow_id, :boundary_role).count
      interaction_counts = PanoramicBoundaryEvent.group(:surface_flow_id).distinct.count(:boundary_pair_id)
      closed_interaction_counts = PanoramicBoundaryEvent.where(boundary_role: %w[egress error])
        .group(:surface_flow_id).distinct.count(:boundary_pair_id)
      terminal_run_ids = PanoramicRun.where(status: %w[completed failed canceled interrupted duplicate]).select(:id)
      open_ingresses = PanoramicBoundaryEvent.where(boundary_role: "ingress")
        .where.not(boundary_pair_id: PanoramicBoundaryEvent.where(boundary_role: %w[egress error]).select(:boundary_pair_id))
      terminal_unclosed_counts = open_ingresses.where(panoramic_run_id: terminal_run_ids)
        .group(:surface_flow_id).distinct.count(:boundary_pair_id)
      observed_run_counts = PanoramicObservation.group(:surface_flow_id).distinct.count(:panoramic_run_id)
      unobserved_run_counts = PanoramicRun.left_outer_joins(:panoramic_observations)
        .where(panoramic_observations: { id: nil }).group(:surface_flow_id).count
      error_counts = PipelineErrorOccurrence.joins(:panoramic_run).group("panoramic_runs.surface_flow_id").count
      held_counts = PanoramicObservation.where(outcome: %w[held deferred review_required])
        .group(:surface_flow_id).count

      rows = FLOW_CATALOG.map do |flow|
        flow_id = flow.fetch(:flow_id)
        observed_run_count = observed_run_counts.fetch(flow_id, 0)
        unobserved_run_count = unobserved_run_counts.fetch(flow_id, 0)
        run_count = observed_run_count + unobserved_run_count
        interaction_count = interaction_counts.fetch(flow_id, 0)
        closed_interaction_count = closed_interaction_counts.fetch(flow_id, 0)
        unclosed_interaction_count = [interaction_count - closed_interaction_count, 0].max
        terminal_unclosed_count = terminal_unclosed_counts.fetch(flow_id, 0)
        roles = %w[ingress egress error].index_with do |role|
          count = boundary_counts.fetch([flow_id, role], 0)
          state = if count.positive?
            "observed"
          elsif interaction_count.positive?
            "observed_zero"
          else
            "mapped_but_unobserved"
          end
          { state: state, count: count }
        end

        {
          flow_id: flow_id,
          name: flow.fetch(:name),
          declared_surfaces: {
            jobs: flow.fetch(:jobs), routes: flow.fetch(:routes),
            graphql_mutations: flow.fetch(:graphql_mutations), mcp_tools: flow.fetch(:mcp_tools),
            cli_commands: flow.fetch(:cli_commands)
          },
          declared_boundaries: {
            ingress: flow.fetch(:ingress_uris),
            egress: flow.fetch(:egress_uris),
            hold: HOLD_BOUNDARY_URIS.fetch(flow_id, []),
            error: flow.fetch(:error_uris)
          },
          boundaries: roles,
          interactions: interaction_count,
          unclosed_interactions: unclosed_interaction_count,
          terminal_unclosed_interactions: terminal_unclosed_count,
          live_unclosed_interactions: [unclosed_interaction_count - terminal_unclosed_count, 0].max,
          run_count: run_count,
          runs_without_observations: unobserved_run_count,
          held_observations: held_counts.fetch(flow_id, 0),
          error_occurrences: error_counts.fetch(flow_id, 0)
        }
      end

      { state: "available", unmapped_boundary_events: PanoramicBoundaryEvent.where(surface_flow_id: nil).count, flows: rows }
    rescue StandardError => error
      Rails.logger.error("Panoramic evidence matrix unavailable: #{error.class}")
      { state: "unavailable", flows: [] }
    end
  end
end
