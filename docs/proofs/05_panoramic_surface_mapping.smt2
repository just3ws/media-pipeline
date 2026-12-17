; Theorem 05: Discovered HTTP, job, GraphQL, and MCP write surfaces are catalogued.
; Generated from live Rails routes/types/jobs and PanoramicFlowPillar::FLOW_CATALOG.
; Any unmapped discovered surface makes the violation query satisfiable.
; Expected verdict: unsat.
(set-logic QF_UF)
(declare-const mapped_0 Bool)
(assert (= mapped_0 true)) ; job AhoyRetentionJob -> platform-hygiene.v1
(declare-const mapped_1 Bool)
(assert (= mapped_1 true)) ; job ClipMontageExtractJob -> clip-montage.v1
(declare-const mapped_2 Bool)
(assert (= mapped_2 true)) ; job DailyActivityReportJob -> activity-reporting.v1
(declare-const mapped_3 Bool)
(assert (= mapped_3 true)) ; job EnrichMediaAssetJob -> media-enrichment.v1
(declare-const mapped_4 Bool)
(assert (= mapped_4 true)) ; job EphemeralitySweepJob -> ephemerality-sweep.v1
(declare-const mapped_5 Bool)
(assert (= mapped_5 true)) ; job EpisodeDailyCycleJob -> episode-synthesis.v1
(declare-const mapped_6 Bool)
(assert (= mapped_6 true)) ; job GoogleDriveWorkspaceSyncJob -> drive-workspace-sync.v1
(declare-const mapped_7 Bool)
(assert (= mapped_7 true)) ; job HydrateMediaAssetJob -> media-hydration.v1
(declare-const mapped_8 Bool)
(assert (= mapped_8 true)) ; job IndexMediaAssetsJob -> platform-hygiene.v1
(declare-const mapped_9 Bool)
(assert (= mapped_9 true)) ; job MaintenanceVacuumJob -> platform-hygiene.v1
(declare-const mapped_10 Bool)
(assert (= mapped_10 true)) ; job PanoramicSloEvaluationJob -> platform-hygiene.v1
(declare-const mapped_11 Bool)
(assert (= mapped_11 true)) ; job PatreonActivityDigestJob -> activity-reporting.v1
(declare-const mapped_12 Bool)
(assert (= mapped_12 true)) ; job PrePublishMetadataSweepJob -> editorial-governance.v1
(declare-const mapped_13 Bool)
(assert (= mapped_13 true)) ; job ProcessMediaAssetJob -> media-enrichment.v1
(declare-const mapped_14 Bool)
(assert (= mapped_14 true)) ; job PublishDispatchJob -> publish-dispatch.v1
(declare-const mapped_15 Bool)
(assert (= mapped_15 true)) ; job PublishMediaAssetJob -> youtube-publication.v1
(declare-const mapped_16 Bool)
(assert (= mapped_16 true)) ; job ScanIntakeQueuesJob -> intake-scan.v1
(declare-const mapped_17 Bool)
(assert (= mapped_17 true)) ; job SiteVideoMetadataSyncJob -> drift-reconciliation.v1
(declare-const mapped_18 Bool)
(assert (= mapped_18 true)) ; job TranscribeMediaJob -> cockpit-transcription.v1
(declare-const mapped_19 Bool)
(assert (= mapped_19 true)) ; job ValidateSyncStateJob -> drift-reconciliation.v1
(declare-const mapped_20 Bool)
(assert (= mapped_20 true)) ; job YoutubeDatalakeSyncJob -> youtube-datalake-sync.v1
(declare-const mapped_21 Bool)
(assert (= mapped_21 true)) ; job YoutubeEmbeddableBackfillJob -> drift-reconciliation.v1
(declare-const mapped_22 Bool)
(assert (= mapped_22 true)) ; job YoutubeMetadataDriftBatchJob -> drift-reconciliation.v1
(declare-const mapped_23 Bool)
(assert (= mapped_23 true)) ; http admin/operations#clear_failed_jobs -> platform-hygiene.v1
(declare-const mapped_24 Bool)
(assert (= mapped_24 true)) ; http admin/operations#publish_next -> publish-dispatch.v1
(declare-const mapped_25 Bool)
(assert (= mapped_25 true)) ; http admin/operations#rotate_logs -> platform-hygiene.v1
(declare-const mapped_26 Bool)
(assert (= mapped_26 true)) ; http admin/operations#run_doctor -> platform-hygiene.v1
(declare-const mapped_27 Bool)
(assert (= mapped_27 true)) ; http admin/operations#stage_drive -> staging-promotion.v1
(declare-const mapped_28 Bool)
(assert (= mapped_28 true)) ; http admin/operations#sweep_corrupt -> intake-scan.v1
(declare-const mapped_29 Bool)
(assert (= mapped_29 true)) ; http admin/operations#sweep_ephemerality -> ephemerality-sweep.v1
(declare-const mapped_30 Bool)
(assert (= mapped_30 true)) ; http episode_sources#add_code_file -> episode-synthesis.v1
(declare-const mapped_31 Bool)
(assert (= mapped_31 true)) ; http episode_sources#content_review -> episode-synthesis.v1
(declare-const mapped_32 Bool)
(assert (= mapped_32 true)) ; http episode_sources#retrieve -> episode-synthesis.v1
(declare-const mapped_33 Bool)
(assert (= mapped_33 true)) ; http episode_sources#review -> episode-synthesis.v1
(declare-const mapped_34 Bool)
(assert (= mapped_34 true)) ; http episode_workbench#create -> episode-synthesis.v1
(declare-const mapped_35 Bool)
(assert (= mapped_35 true)) ; http episode_workbench#create_package -> episode-synthesis.v1
(declare-const mapped_36 Bool)
(assert (= mapped_36 true)) ; http episode_workbench#review -> episode-synthesis.v1
(declare-const mapped_37 Bool)
(assert (= mapped_37 true)) ; http episode_workbench#review_package -> episode-synthesis.v1
(declare-const mapped_38 Bool)
(assert (= mapped_38 true)) ; http episode_workbench#revise_package -> episode-synthesis.v1
(declare-const mapped_39 Bool)
(assert (= mapped_39 true)) ; http errors#reopen -> platform-hygiene.v1
(declare-const mapped_40 Bool)
(assert (= mapped_40 true)) ; http errors#resolve -> platform-hygiene.v1
(declare-const mapped_41 Bool)
(assert (= mapped_41 true)) ; http media_assets#bypass_publication_guard -> editorial-governance.v1
(declare-const mapped_42 Bool)
(assert (= mapped_42 true)) ; http media_assets#cancel -> lifecycle-control.v1
(declare-const mapped_43 Bool)
(assert (= mapped_43 true)) ; http media_assets#complete_cancel_after_upload -> lifecycle-control.v1
(declare-const mapped_44 Bool)
(assert (= mapped_44 true)) ; http media_assets#complete_editorial_review -> editorial-governance.v1
(declare-const mapped_45 Bool)
(assert (= mapped_45 true)) ; http media_assets#mark_duplicate -> lifecycle-control.v1
(declare-const mapped_46 Bool)
(assert (= mapped_46 true)) ; http media_assets#mike_said_so_override -> editorial-governance.v1
(declare-const mapped_47 Bool)
(assert (= mapped_47 true)) ; http media_assets#propagate -> editorial-governance.v1
(declare-const mapped_48 Bool)
(assert (= mapped_48 true)) ; http media_assets#recover_interruption -> lifecycle-control.v1
(declare-const mapped_49 Bool)
(assert (= mapped_49 true)) ; http media_assets#refresh_screencaps -> editorial-governance.v1
(declare-const mapped_50 Bool)
(assert (= mapped_50 true)) ; http media_assets#refresh_stats -> editorial-governance.v1
(declare-const mapped_51 Bool)
(assert (= mapped_51 true)) ; http media_assets#reprocess -> lifecycle-control.v1
(declare-const mapped_52 Bool)
(assert (= mapped_52 true)) ; http media_assets#restore -> lifecycle-control.v1
(declare-const mapped_53 Bool)
(assert (= mapped_53 true)) ; http media_assets#reveal_source -> editorial-governance.v1
(declare-const mapped_54 Bool)
(assert (= mapped_54 true)) ; http media_assets#set_privacy -> editorial-governance.v1
(declare-const mapped_55 Bool)
(assert (= mapped_55 true)) ; http media_assets#sync_captions -> editorial-governance.v1
(declare-const mapped_56 Bool)
(assert (= mapped_56 true)) ; http media_assets#sync_playlist -> editorial-governance.v1
(declare-const mapped_57 Bool)
(assert (= mapped_57 true)) ; http media_assets#toggle_evergreen -> editorial-governance.v1
(declare-const mapped_58 Bool)
(assert (= mapped_58 true)) ; http media_assets#update -> editorial-governance.v1
(declare-const mapped_59 Bool)
(assert (= mapped_59 true)) ; http media_assets#verify_sync -> editorial-governance.v1
(declare-const mapped_60 Bool)
(assert (= mapped_60 true)) ; http operations#enqueue_all_staged -> staging-promotion.v1
(declare-const mapped_61 Bool)
(assert (= mapped_61 true)) ; http operations#enqueue_staged -> staging-promotion.v1
(declare-const mapped_62 Bool)
(assert (= mapped_62 true)) ; http operations#generate_report -> activity-reporting.v1
(declare-const mapped_63 Bool)
(assert (= mapped_63 true)) ; http operations#pause -> lifecycle-control.v1
(declare-const mapped_64 Bool)
(assert (= mapped_64 true)) ; http operations#requeue -> lifecycle-control.v1
(declare-const mapped_65 Bool)
(assert (= mapped_65 true)) ; http operations#requeue_all_failed -> lifecycle-control.v1
(declare-const mapped_66 Bool)
(assert (= mapped_66 true)) ; http operations#resume -> lifecycle-control.v1
(declare-const mapped_67 Bool)
(assert (= mapped_67 true)) ; http operations#scan -> intake-scan.v1
(declare-const mapped_68 Bool)
(assert (= mapped_68 true)) ; http operations#sync_datalake -> youtube-datalake-sync.v1
(declare-const mapped_69 Bool)
(assert (= mapped_69 true)) ; http operations#sync_targets -> drift-reconciliation.v1
(declare-const mapped_70 Bool)
(assert (= mapped_70 true)) ; http operations#verify_all_sync -> drift-reconciliation.v1
(declare-const mapped_71 Bool)
(assert (= mapped_71 true)) ; http reports#destroy -> activity-reporting.v1
(declare-const mapped_72 Bool)
(assert (= mapped_72 true)) ; http reports#generate -> activity-reporting.v1
(declare-const mapped_73 Bool)
(assert (= mapped_73 true)) ; http reports#mark_patreon_published -> activity-reporting.v1
(declare-const mapped_74 Bool)
(assert (= mapped_74 true)) ; http transcriptions#create -> cockpit-transcription.v1
(declare-const mapped_75 Bool)
(assert (= mapped_75 true)) ; http transcriptions#preflight -> cockpit-transcription.v1
(declare-const mapped_76 Bool)
(assert (= mapped_76 true)) ; http transcriptions#update -> cockpit-transcription.v1
(declare-const mapped_77 Bool)
(assert (= mapped_77 true)) ; graphql retryAsset -> lifecycle-control.v1
(declare-const mapped_78 Bool)
(assert (= mapped_78 true)) ; graphql syncTargets -> drift-reconciliation.v1
(declare-const mapped_79 Bool)
(assert (= mapped_79 true)) ; graphql triggerScan -> intake-scan.v1
(declare-const mapped_80 Bool)
(assert (= mapped_80 true)) ; graphql updateMediaAsset -> editorial-governance.v1
(declare-const mapped_81 Bool)
(assert (= mapped_81 true)) ; mcp media_pipeline_trigger_scan -> intake-scan.v1
(declare-const mapped_82 Bool)
(assert (= mapped_82 true)) ; mcp media_pipeline_retry_asset -> lifecycle-control.v1
(assert (or (not mapped_0) (not mapped_1) (not mapped_2) (not mapped_3) (not mapped_4) (not mapped_5) (not mapped_6) (not mapped_7) (not mapped_8) (not mapped_9) (not mapped_10) (not mapped_11) (not mapped_12) (not mapped_13) (not mapped_14) (not mapped_15) (not mapped_16) (not mapped_17) (not mapped_18) (not mapped_19) (not mapped_20) (not mapped_21) (not mapped_22) (not mapped_23) (not mapped_24) (not mapped_25) (not mapped_26) (not mapped_27) (not mapped_28) (not mapped_29) (not mapped_30) (not mapped_31) (not mapped_32) (not mapped_33) (not mapped_34) (not mapped_35) (not mapped_36) (not mapped_37) (not mapped_38) (not mapped_39) (not mapped_40) (not mapped_41) (not mapped_42) (not mapped_43) (not mapped_44) (not mapped_45) (not mapped_46) (not mapped_47) (not mapped_48) (not mapped_49) (not mapped_50) (not mapped_51) (not mapped_52) (not mapped_53) (not mapped_54) (not mapped_55) (not mapped_56) (not mapped_57) (not mapped_58) (not mapped_59) (not mapped_60) (not mapped_61) (not mapped_62) (not mapped_63) (not mapped_64) (not mapped_65) (not mapped_66) (not mapped_67) (not mapped_68) (not mapped_69) (not mapped_70) (not mapped_71) (not mapped_72) (not mapped_73) (not mapped_74) (not mapped_75) (not mapped_76) (not mapped_77) (not mapped_78) (not mapped_79) (not mapped_80) (not mapped_81) (not mapped_82)))
(check-sat)
