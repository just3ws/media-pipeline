# Graph Report - media-pipeline  (2026-11-12)

## Corpus Check
- 348 files · ~180,615 words
- Verdict: corpus is large enough that graph structure adds value.

## Summary
- 1829 nodes · 2465 edges · 299 communities (97 shown, 64 thin omitted)
- Extraction: 99% EXTRACTED · 1% INFERRED · 0% AMBIGUOUS · INFERRED: 20 edges (avg confidence: 0.85)
- Token cost: 0 input · 0 output

## Graph Freshness
- Built from commit: `586bdc00`
- Run `git rev-parse HEAD` and compare to check if the graph is stale.
- Run `graphify update .` after code changes (no API cost).

## Community Hubs (Navigation)
- Panoramic View: Media Publication Pipeline Cartography
- PanoramicMultiPlaylistVerifier
- PipelineConfigService
- Subcommands
- Media Pipeline Owner's Manual
- StagingPromotionService
- properties
- properties
- PipelineStatusService
- site_sync_service.rb
- enum
- 2. Core Operational Tenets
- GoogleDriveClient
- TranscriptEnrichmentService
- mp-svc
- 4. Key Logic Contracts & Edge Case Defenses
- MediaAsset
- 1. GraphQL API (`/graphql`)
- Enrich / Publish Lane Partition Specification
- SolidQueueOtel
- PipelineInventoryService
- SentimentInsightClassifierService
- mp-devtools
- Media Pipeline Operator
- Types
- PanoramicFlowRegistry
- Types::MediaTargetType
- Ahoy::Store
- Media Pipeline Feature Migration & Parity Audit Matrix
- mcp.json
- Media Metadata Curator
- Mutations
- Resolvers
- Types
- Types
- Types
- Types
- Types
- Types
- Types
- Types
- Types
- Types
- Types
- Types
- Types
- DatabaseBackupService
- MediaPipeline
- pull_request_template.md
- Media Pipeline Auditor
- ApplicationMailer
- mp
- CreateMediaTargets
- CreateMediaAssets
- AddPublicationAndLessonsToMediaAssets
- AddContextToMediaTargets
- CreateMediaAssetHistory
- CreateAhoyVisitsAndEvents
- AddExifAndSyncStateToMediaAssets
- ChangeFileSizeBytesToBigintInMediaAssets
- CreateMediaAssetChunks
- RemoveRedundantDuplicateIndexes
- application_helper.rb
- controllers/application.js
- mp-corrupt
- mp-fmt
- mp-lint
- MediaTarget
- Media Pipeline Workflow Map
- mp-verify
- post-commit
- pre-commit
- pre-push
- env_val
- Panoramic Workflow Comparison, SLI Collection, and SLOs
- .compare
- media_pipeline_coordinated_copy.swift
- PanoramicFlowDefinition
- Media Publication Pipeline
- MediaRecoveryService
- post-checkout
- SoundAboveCurriculumService
- required
- telemetry
- .report
- README.md
- .payload
- null
- AGENTS.md: Media Pipeline Agent Profile & Architecture
- AddEvergreenToMediaAssets
- ephemerality_service.rb
- PanoramicController
- VideoTitleCurationService
- audit_report
- MediaAssetsController
- operations_health_service.rb
- RTK.md
- PanoramicRunVisualizer
- cadence_analyzer_service.rb
- GeolocationBackfillService
- GEMINI.md: Gemini CLI & Antigravity Project Guidance
- panoramic_trail_service.rb
- youtube_request_logger_service.rb
- properties
- .perform
- required
- ApplicationRecord
- ApplicationController
- ScanIntakeQueuesJob
- Panoramic View Public Tracer
- YoutubeUploadReconciliationService
- round_robin_publish_selector_service.rb
- AddYoutubeUploadSessionUrlToMediaAssets
- CreateDailyActivityReports
- AddDefaultAudioLanguageToMediaTargets
- MediaStaging
- OperationsController
- Mutations::UpdateMediaAsset
- pipeline_operations_service.rb
- VideoReconciliationService
- AddTranscriptionPromptToMediaTargets
- AddMediaCancellationRequest
- Operator Cancellation and POSIX Signal Recovery Plan
- Admin::OperationsController
- Panoramic View calibration snapshots
- Service Administration
- media/README.md
- DailyActivityReportService
- MediaIdentityBackfillService
- AddMediaContentIdentity
- Panoramic View
- Lifecycle Gap Closure
- ValidateSyncStateJob
- properties
- .call
- AddTestOnlyToMediaTargets
- AddPanoramicPathDuration
- mp-panoramic
- intake_quarantine_service.rb
- PanoramicBpmnExporter
- PanoramicDiagramRenderer
- ApplicationJob
- Media Pipeline Operations & Runbooks
- PatreonCompanionPostService
- .sync_candidates
- PanoramicTrailService
- Mutations::TriggerScan
- PublishDispatchJob
- DailyActivityReport
- .handle_tool_call
- ProcessMediaAssetJob
- ztranscribe_subsystem_health_service.rb
- MediaEnrichmentSteps
- pipeline_classifier_service.rb
- MediaAssetEvent
- Media Pipeline Architecture & System Boundaries
- ApiController
- mp-status
- DashboardController
- ApplicationController
- DailyActivityReportJob

## God Nodes (most connected - your core abstractions)
1. `MediaAsset` - 104 edges
2. `PipelineConfigService` - 64 edges
3. `env_val()` - 36 edges
4. `YoutubeClient` - 31 edges
5. `MediaTarget` - 28 edges
6. `YoutubeQuotaService` - 26 edges
7. `PanoramicFlowDefinition` - 23 edges
8. `MediaAssetsController` - 23 edges
9. `ScanIntakeQueuesJob` - 20 edges
10. `PanoramicRun` - 18 edges

## Surprising Connections (you probably didn't know these)
- `fallback_target_id()` --references--> `MediaAsset`  [EXTRACTED]
  app/services/round_robin_publish_selector_service.rb → app/models/media_asset.rb
- `queue_metrics()` --references--> `PipelineConfigService`  [EXTRACTED]
  app/services/operations_health_service.rb → app/services/pipeline_config_service.rb
- `state_file()` --references--> `PipelineConfigService`  [EXTRACTED]
  app/services/round_robin_publish_selector_service.rb → app/services/pipeline_config_service.rb
- `log_file()` --references--> `PipelineConfigService`  [EXTRACTED]
  app/services/youtube_request_logger_service.rb → app/services/pipeline_config_service.rb
- `check_binaries()` --calls--> `PipelineConfigService`  [EXTRACTED]
  app/services/ztranscribe_subsystem_health_service.rb → app/services/pipeline_config_service.rb

## Import Cycles
- None detected.

## Communities (299 total, 64 thin omitted)

### Community 0 - "Panoramic View: Media Publication Pipeline Cartography"
Cohesion: 0.05
Nodes (34): 1. Spatial Topology, 2. Temporal Lifecycle, 3. Telemetry and Evidence, 4. Failure and Recovery Invariants, Cancellation contract rollout, Content identity and duplication, Continuity of Care: The Shift Handoff Protocol, Operational invariants (+26 more)

### Community 1 - "PanoramicMultiPlaylistVerifier"
Cohesion: 0.18
Nodes (12): audit_recent(), empty_report(), PanoramicMultiPlaylistVerifier, PanoramicMultiPlaylistVerifier::SequenceViolation, StandardError, verify_sequence(), audit_configuration(), PanoramicSequenceSchedulerVerifier (+4 more)

### Community 2 - "PipelineConfigService"
Cohesion: 0.07
Nodes (27): CanonicalTranscriptionEnqueueService, EphemeralityService, PipelineConfigService, StandardError, YoutubeClient, YoutubeClient::QuotaExceededError, YoutubeClient::UploadSessionExpiredError, can_afford?() (+19 more)

### Community 3 - "Subcommands"
Cohesion: 0.11
Nodes (17): 10. `mp-verify`, 11. `mp-panoramic`, 12. `mp-playlists`, 13. `mp-languages`, 14. `mp-quota`, 1. `mp-status`, 2. `mp-reconcile`, 3. `mp-recover` (+9 more)

### Community 4 - "Media Pipeline Owner's Manual"
Cohesion: 0.15
Nodes (13): At a glance, Channel and playlist setup, Later implementation checklist, Launchd, services, ports, and URLs, Lifecycle invariants, Media Pipeline Owner's Manual, One-time authorization and access, Owner identity and project lineage (+5 more)

### Community 5 - "StagingPromotionService"
Cohesion: 0.18
Nodes (7): format_size(), inspect_file(), load_companion_context(), parse_recording_date(), promote(), promote_all(), StagingPromotionService

### Community 6 - "properties"
Cohesion: 0.10
Nodes (20): minimum, type, type, type, properties, type, asset_count, elapsed_seconds (+12 more)

### Community 7 - "properties"
Cohesion: 0.07
Nodes (30): properties, required, type, maximum, minimum, type, enum, type (+22 more)

### Community 9 - "site_sync_service.rb"
Cohesion: 0.35
Nodes (12): atomic_write(), generate_slug(), load_video_manifest!(), register_in_video_assets(), remove_private_interviews!(), remove_unreferenced_caption_files!(), remove_unreferenced_transcripts!(), retract_caption_export!() (+4 more)

### Community 10 - "enum"
Cohesion: 0.07
Nodes (36): minimum, type, minimum, type, minimum, type, minimum, type (+28 more)

### Community 11 - "2. Core Operational Tenets"
Cohesion: 0.11
Nodes (17): 1. Executive Summary & Purpose, 2. Core Operational Tenets, 3. System Context & Component Topology, 4. Key Publishing Tracks & Content Calibration, 5. Non-Negotiable Engineering Constraints, Content identity and explicit reprocessing, Lifecycle administration contract, Media Pipeline System: Purpose Specification & Core Mission (+9 more)

### Community 14 - "mp-svc"
Cohesion: 0.53
Nodes (12): mp-service script, mp-svc script, check_status(), get_uid(), install_service(), restart_service(), run_doctor(), show_help() (+4 more)

### Community 15 - "4. Key Logic Contracts & Edge Case Defenses"
Cohesion: 0.15
Nodes (12): 1. Architectural Blueprint & Scripts Overview, 1. In-Flight Upload Stability Guard, 2. Directory & Queue Topology (Maildir Discipline), 2. Upstream YouTube Quota Management and Cooldown, 3. Self-Healing Process Liveness and Stranded File Recovery, 3. Substate Lifecycle & State Machine, 4. Key Logic Contracts & Edge Case Defenses, 4. Zero Permanent Local Footprint Eviction (+4 more)

### Community 16 - "MediaAsset"
Cohesion: 0.08
Nodes (4): MediaAsset, find_asset(), find_asset(), find_asset()

### Community 17 - "1. GraphQL API (`/graphql`)"
Cohesion: 0.17
Nodes (11): 1. GraphQL API (`/graphql`), 2. REST & SSE Endpoints, 3. Schema Definitions, Example Mutations, Example Queries, Interactive GraphiQL IDE, Media Pipeline API Reference, Media Targets with Nested Assets (+3 more)

### Community 20 - "Enrich / Publish Lane Partition Specification"
Cohesion: 0.09
Nodes (21): 1. Problem, 2. Decision, 3. Seams and compatibility, 4. Configuration (NIST SP 800-53 CM-6), 5. Surfaces, 6. Live state backfill, 7. Acceptance, 8. End-to-end completion plan (+13 more)

### Community 22 - "PipelineInventoryService"
Cohesion: 0.27
Nodes (3): PipelineInventoryService, PipelineInventoryService::InventoryItem, PipelineInventoryService::SourceAuditItem

### Community 23 - "SentimentInsightClassifierService"
Cohesion: 0.17
Nodes (4): analyze(), analyze_asset(), empty_result(), SentimentInsightClassifierService

### Community 24 - "mp-devtools"
Cohesion: 0.52
Nodes (6): mp-devtools script, cmd_audit(), cmd_config(), cmd_launch(), cmd_test(), show_help()

### Community 25 - "Media Pipeline Operator"
Cohesion: 0.33
Nodes (5): Command-Line Operations Suite, Daily YouTube Quota Cooldown Handling, Media Pipeline Operator, Operational Cockpit & URLs, Queue State Machine & Maildir Layout

### Community 26 - "Types"
Cohesion: 0.33
Nodes (4): Types, Types::BaseInterface, Types, Types::NodeType

### Community 27 - "PanoramicFlowRegistry"
Cohesion: 0.21
Nodes (9): PanoramicFlowRegistry, PanoramicFlowRegistry::UnknownFlow, StandardError, http_get(), PanoramicSubprocessVerifier, proof_call_activity_mappings(), proof_dual_ingress_and_shared_convergence(), proof_flow_contracts() (+1 more)

### Community 28 - "Types::MediaTargetType"
Cohesion: 0.40
Nodes (3): BaseObject, Types, Types::MediaTargetType

### Community 30 - "Media Pipeline Feature Migration & Parity Audit Matrix"
Cohesion: 0.40
Nodes (4): 1. Comprehensive Feature Parity Matrix, 2. Key Architectural Enhancements in the New Microservice, 3. Operational Sign-Off & Verification, Media Pipeline Feature Migration & Parity Audit Matrix

### Community 31 - "mcp.json"
Cohesion: 0.40
Nodes (4): npx, ruby, chrome-devtools, media-pipeline

### Community 32 - "Media Metadata Curator"
Cohesion: 0.50
Nodes (3): Content Propagation Workflow, Editorial Boundaries & Constraints, Media Metadata Curator

### Community 33 - "Mutations"
Cohesion: 0.50
Nodes (3): Mutations, Mutations::BaseMutation, RelayClassicMutation

### Community 34 - "Resolvers"
Cohesion: 0.50
Nodes (3): Resolvers, Resolvers::BaseResolver, Resolver

### Community 35 - "Types"
Cohesion: 0.50
Nodes (3): Types, Types::BaseArgument, Argument

### Community 36 - "Types"
Cohesion: 0.50
Nodes (3): BaseObject, Types, Types::BaseConnection

### Community 37 - "Types"
Cohesion: 0.50
Nodes (3): BaseObject, Types, Types::BaseEdge

### Community 38 - "Types"
Cohesion: 0.50
Nodes (3): Types, Types::BaseEnum, Enum

### Community 39 - "Types"
Cohesion: 0.50
Nodes (3): Types, Types::BaseField, Field

### Community 40 - "Types"
Cohesion: 0.50
Nodes (3): Types, Types::BaseInputObject, InputObject

### Community 41 - "Types"
Cohesion: 0.50
Nodes (3): Types, Types::BaseObject, Object

### Community 42 - "Types"
Cohesion: 0.50
Nodes (3): Types, Types::BaseScalar, Scalar

### Community 43 - "Types"
Cohesion: 0.50
Nodes (3): Types, Types::BaseUnion, Union

### Community 44 - "Types"
Cohesion: 0.50
Nodes (3): BaseObject, Types, Types::MediaAssetType

### Community 45 - "Types"
Cohesion: 0.50
Nodes (3): BaseObject, Types, Types::MutationType

### Community 46 - "Types"
Cohesion: 0.50
Nodes (3): BaseObject, Types, Types::PipelineStatusType

### Community 47 - "Types"
Cohesion: 0.50
Nodes (3): BaseObject, Types, Types::QueueMetricsType

### Community 49 - "MediaPipeline"
Cohesion: 0.50
Nodes (3): Application, MediaPipeline, MediaPipeline::Application

### Community 50 - "pull_request_template.md"
Cohesion: 0.50
Nodes (3): Description, Panoramic View Impact, Quality and Verification Checklist

### Community 70 - "MediaTarget"
Cohesion: 0.10
Nodes (9): Mutations, Mutations::SyncTargets, BaseMutation, MediaTarget, LegacyMigrationService, storage_conventions_report(), count_staged(), TargetSyncService (+1 more)

### Community 71 - "Media Pipeline Workflow Map"
Cohesion: 0.15
Nodes (12): Active cancellation, Asset lifecycle and decision points, Duplicate intake and deliberate reprocessing, Failure paths and safety rules, Implementation map, Media Pipeline Workflow Map, Operator cancellation and interruption, Runtime sequence (+4 more)

### Community 75 - "post-commit"
Cohesion: 0.40
Nodes (4): post-commit script, GRAPHIFY_CHANGED, GRAPHIFY_REBUILD_LOG, PYTHONHASHSEED

### Community 150 - "env_val"
Cohesion: 0.06
Nodes (35): bind_host(), cloud_bases(), cloud_root_pattern(), cloud_root_patterns(), cooldown_state_file(), credentials_paths(), daily_reports_dir(), dehum_archive_dir() (+27 more)

### Community 152 - "Panoramic Workflow Comparison, SLI Collection, and SLOs"
Cohesion: 0.13
Nodes (15): Acceptance criteria, Add a Panoramic path, Application and integration pattern mapping, Baseline before this implementation, Dashboard and operator tools, Domain identifiers, Implementation sequence, Implemented in this slice (+7 more)

### Community 153 - ".compare"
Cohesion: 0.26
Nodes (4): PanoramicComparisonService, PanoramicComparisonService::IncompatibleRuns, StandardError, PanoramicRunQueryService

### Community 154 - "media_pipeline_coordinated_copy.swift"
Cohesion: 0.25
Nodes (8): CopyFailure, fail(), CustomStringConvertible, Darwin, Error, Foundation, Never, String

### Community 155 - "PanoramicFlowDefinition"
Cohesion: 0.09
Nodes (5): PanoramicFlowDefinition, default(), definitions(), fetch(), for_target()

### Community 156 - "Media Publication Pipeline"
Cohesion: 0.20
Nodes (10): Architectural Topology, Documentation, Git Hooks, Key Capabilities, Media Publication Pipeline, Platform version, Quality Gates, Linters, and Git Hooks, Running Quality Gates (+2 more)

### Community 158 - "post-checkout"
Cohesion: 0.50
Nodes (3): post-checkout script, GRAPHIFY_REBUILD_LOG, PYTHONHASHSEED

### Community 161 - "required"
Cohesion: 0.12
Nodes (19): required, type, recent_events, targets, items, type, items, items (+11 more)

### Community 162 - "telemetry"
Cohesion: 0.20
Nodes (10): type, type, collector_online, endpoint, telemetry, properties, required, type (+2 more)

### Community 163 - ".report"
Cohesion: 0.27
Nodes (3): PanoramicCalibrationService, proof_domain_boundaries_health(), ZtranscribeSubsystemHealthService

### Community 164 - "README.md"
Cohesion: 0.18
Nodes (5): Media Pipeline Entity-Relationship Diagram, State Machine Lifecycle, 1. Software & Code (GNU AGPLv3), 2. Documentation, Architecture & Schemas (CC BY-NC-SA 4.0), Licensing Terms

### Community 167 - ".payload"
Cohesion: 0.14
Nodes (4): BaseObject, Types, Types::QueryType, RoundRobinPublishSelectorService

### Community 168 - "null"
Cohesion: 0.20
Nodes (14): type, error, reason, resets_at, target, title, video_id, type (+6 more)

### Community 169 - "AGENTS.md: Media Pipeline Agent Profile & Architecture"
Cohesion: 0.08
Nodes (23): 1. Place in the Ecosystem, 2. Where to Find Information & Context, 3. How to Get Help & Diagnostics, 4. Required Invariants & Ground Truth, 5. Background Jobs & Two-Lane Decoupled Workflow, 6. Pre-Commit Verification Contract, Agent guardrails for user-directed publication, AGENTS.md: Media Pipeline Agent Profile & Architecture (+15 more)

### Community 172 - "ephemerality_service.rb"
Cohesion: 0.73
Nodes (5): deduplicate_playlist_items!(), evergreen_asset?(), evergreen_video_ids_for(), extract_video_id(), reconcile!()

### Community 173 - "PanoramicController"
Cohesion: 0.18
Nodes (3): PanoramicController, CanonicalTranscriptionStatusService, ApplicationController

### Community 174 - "VideoTitleCurationService"
Cohesion: 0.10
Nodes (6): enrich_asset!(), RetroactiveEnrichmentService, VideoMetadataExtractor, VideoTitleCurationService, VideoTitleCurationService::Result, VideoTitleGenerator

### Community 175 - "audit_report"
Cohesion: 0.67
Nodes (3): audit_report(), safe_anchored_path?(), validate!()

### Community 178 - "operations_health_service.rb"
Cohesion: 0.07
Nodes (19): MediaAssetChunk, MediaAssetVersion, AssetVectorIndexService, index_all_unindexed!(), index_asset!(), EmbeddingService, search(), daemon_statuses() (+11 more)

### Community 182 - "cadence_analyzer_service.rb"
Cohesion: 0.53
Nodes (5): analyze_asset(), CadenceAnalyzerService, cohort_summary(), compute_sentiment(), compute_themes()

### Community 185 - "GEMINI.md: Gemini CLI & Antigravity Project Guidance"
Cohesion: 0.22
Nodes (8): Ecosystem Context & Lateral Information Retrieval, GEMINI.md: Gemini CLI & Antigravity Project Guidance, How to Get Help & Diagnostics, How to Query Knowledge & Code Graphs, Non-Negotiable Canonical Entity Naming & Ground Truth, Required Project Context, The Ponytail Principle: Reducing Premature Technical Debt, Verification Gates & Quality Contracts

### Community 189 - "panoramic_trail_service.rb"
Cohesion: 0.11
Nodes (29): PanoramicObservation, PanoramicRun, PanoramicSloEvaluator, add_route_measurements!(), attach_trace_context(), base_attributes(), checkpoint_attempt(), checkpoint!() (+21 more)

### Community 190 - "youtube_request_logger_service.rb"
Cohesion: 0.22
Nodes (12): append_entry(), each_line_reverse(), extract_params(), generate_optimization_insights(), has_close_calls?(), log_file(), log_request(), read_entries() (+4 more)

### Community 191 - "properties"
Cohesion: 0.13
Nodes (15): type, type, properties, host, port, quota, service, timestamp (+7 more)

### Community 199 - ".perform"
Cohesion: 0.19
Nodes (4): MediaLaneFailure, EnrichMediaAssetJob, HydrateMediaAssetJob, MediaContentIdentityService

### Community 200 - "required"
Cohesion: 0.12
Nodes (15): description, $id, required, $schema, title, type, host, port (+7 more)

### Community 201 - "ApplicationRecord"
Cohesion: 0.17
Nodes (6): AhoyDashboardController, Ahoy::Event, Ahoy::Visit, ApplicationRecord, Base, PanoramicSloEvaluation

### Community 202 - "ApplicationController"
Cohesion: 0.06
Nodes (16): ApplicationController, Base, GraphqlController, IntelligenceController, LiveStreamController, MediaPipelineSchema, ask(), clean_output() (+8 more)

### Community 204 - "Panoramic View Public Tracer"
Cohesion: 0.20
Nodes (10): Dashboard layout, Evidence limits, Panoramic View Public Tracer, Public playlist, Purpose, Quota and public disclosure, Run procedure, Separate control execution: November 2, 2026 (+2 more)

### Community 206 - "round_robin_publish_selector_service.rb"
Cohesion: 0.21
Nodes (10): default_targets_scope(), fallback_target_id(), next_candidate!(), peek_candidate(), recent_evaluations(), record_last_dispatched_target_id!(), select_candidate(), state_file() (+2 more)

### Community 213 - "MediaStaging"
Cohesion: 0.26
Nodes (3): MediaStaging, MediaStaging::StagingDeferred, StandardError

### Community 215 - "Mutations::UpdateMediaAsset"
Cohesion: 0.40
Nodes (3): Mutations, Mutations::UpdateMediaAsset, BaseMutation

### Community 216 - "pipeline_operations_service.rb"
Cohesion: 0.22
Nodes (16): PublishMediaAssetJob, categorize_blocked_reason(), determine_recovery_strategy(), dispatch_enriched_asset(), dispatch_pending_asset(), find_asset(), find_physical_source(), PipelineOperationsService (+8 more)

### Community 229 - "Operator Cancellation and POSIX Signal Recovery Plan"
Cohesion: 0.13
Nodes (14): 1. Preserve source identity and clarify residency, 2. Add explicit, reversible operator cancellation, 3. Define POSIX signal handling and recovery, 4. Make Panoramic View represent dispositions accurately, 5. Apply cancellation to the confirmed throwaway recordings, Acceptance checks, Activation update, Backfill and recovery follow-up (+6 more)

### Community 234 - "Admin::OperationsController"
Cohesion: 0.20
Nodes (3): Admin, Admin::OperationsController, EphemeralitySweepJob

### Community 237 - "Service Administration"
Cohesion: 0.22
Nodes (9): Health and Video Reconciliation, Launchd Daemon, Local storage release check, Nginx Vhost, Publication and transcript completion, Publication batch preflight, Queue Queries and Intelligent Recovery CLI, Service Administration (+1 more)

### Community 244 - "DailyActivityReportService"
Cohesion: 0.23
Nodes (4): backfill(), DailyActivityReportService, generate_report(), reports_dir()

### Community 249 - "Panoramic View"
Cohesion: 0.40
Nodes (4): Calibrate before setting targets, Interpret identifiers and outcomes, Panoramic View, Read workflow evidence

### Community 250 - "Lifecycle Gap Closure"
Cohesion: 0.50
Nodes (3): Active cancellation implementation, Delivered work, Lifecycle Gap Closure

### Community 252 - "properties"
Cohesion: 0.10
Nodes (21): minimum, type, type, daily_budget, in_cooldown, remaining_units, spent_today, video_insert_calls_remaining (+13 more)

### Community 258 - "intake_quarantine_service.rb"
Cohesion: 0.43
Nodes (5): corrupt_reason(), notify!(), probe_ok?(), quarantine!(), record!()

### Community 270 - "ApplicationJob"
Cohesion: 0.18
Nodes (5): ApplicationJob, Base, IndexMediaAssetsJob, MaintenanceVacuumJob, PanoramicSloEvaluationJob

### Community 273 - "Media Pipeline Operations & Runbooks"
Cohesion: 0.29
Nodes (6): 1. YouTube Quota Cooldown, 2. Retrying Failed Jobs, Database Backups, Failure Redress, Media Pipeline Operations & Runbooks, Panoramic View operations

### Community 274 - "PatreonCompanionPostService"
Cohesion: 0.14
Nodes (5): generate_post(), PatreonCompanionPostService, stage_post!(), dispatch!(), PostPublishDispatcher

### Community 276 - "PanoramicTrailService"
Cohesion: 0.15
Nodes (4): PanoramicTrailService, StandardError, SiteSyncService, SiteSyncService::SyncError

### Community 277 - "Mutations::TriggerScan"
Cohesion: 0.40
Nodes (3): Mutations, Mutations::TriggerScan, BaseMutation

### Community 281 - "ProcessMediaAssetJob"
Cohesion: 0.18
Nodes (6): Mutations, Mutations::RetryAsset, BaseMutation, ProcessMediaAssetJob, ProcessMediaAssetJob::StagingDeferred, StagingDeferred

### Community 283 - "ztranscribe_subsystem_health_service.rb"
Cohesion: 0.22
Nodes (4): check(), check_binaries(), determine_status(), status_summary()

### Community 285 - "pipeline_classifier_service.rb"
Cohesion: 0.50
Nodes (3): classify_archetype(), normalize_distribution(), PipelineClassifierService

### Community 286 - "MediaAssetEvent"
Cohesion: 0.28
Nodes (5): MediaAssetEvent, derive_checkpoint_durations!(), fetch(), recent(), check_recent_telemetry()

### Community 287 - "Media Pipeline Architecture & System Boundaries"
Cohesion: 0.40
Nodes (4): 1. Clean System Boundaries, 2. Telemetry and Golden Signals, 3. Storage Hierarchy and Zero Disk Waste, Media Pipeline Architecture & System Boundaries

## Knowledge Gaps
- **326 isolated node(s):** `Companion Repositories & Their Roles`, `Cross-Tool Handoffs (Immediate Working Context)`, `System & Architecture Knowledge Graphs (`graphify`)`, `CareerOS Datalake & Historical Content (Transcripts & Dossiers)`, `Centralized Pipeline Configuration (`PipelineConfigService`)` (+321 more)
  These have ≤1 connection - possible missing edges or undocumented components. (Counts symbols only; 874 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)
- **64 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `MediaAsset` connect `MediaAsset` to `PanoramicMultiPlaylistVerifier`, `PipelineConfigService`, `StagingPromotionService`, `PipelineStatusService`, `.sync_candidates`, `PanoramicTrailService`, `PublishDispatchJob`, `PipelineInventoryService`, `.handle_tool_call`, `ProcessMediaAssetJob`, `MediaRecoveryService`, `mp-status`, `DashboardController`, `.payload`, `ephemerality_service.rb`, `VideoTitleCurationService`, `MediaAssetsController`, `operations_health_service.rb`, `GeolocationBackfillService`, `MediaTarget`, `.perform`, `ApplicationRecord`, `ScanIntakeQueuesJob`, `YoutubeUploadReconciliationService`, `round_robin_publish_selector_service.rb`, `OperationsController`, `Mutations::UpdateMediaAsset`, `pipeline_operations_service.rb`, `VideoReconciliationService`, `DailyActivityReportService`, `MediaIdentityBackfillService`, `ValidateSyncStateJob`?**
  _High betweenness centrality (0.103) - this node is a cross-community bridge._
- **Why does `PipelineConfigService` connect `PipelineConfigService` to `PanoramicMultiPlaylistVerifier`, `StagingPromotionService`, `PipelineStatusService`, `GoogleDriveClient`, `MediaAsset`, `pipeline_config_service.rb`, `.sync_candidates`, `PublishDispatchJob`, `PipelineInventoryService`, `.handle_tool_call`, `ztranscribe_subsystem_health_service.rb`, `MediaEnrichmentSteps`, `.payload`, `VideoTitleCurationService`, `operations_health_service.rb`, `youtube_request_logger_service.rb`, `MediaTarget`, `ScanIntakeQueuesJob`, `round_robin_publish_selector_service.rb`, `MediaStaging`, `OperationsController`, `pipeline_operations_service.rb`, `Admin::OperationsController`, `DailyActivityReportService`, `.call`?**
  _High betweenness centrality (0.084) - this node is a cross-community bridge._
- **Why does `MediaAssetEvent` connect `MediaAssetEvent` to `mp-status`, `PipelineStatusService`, `ApplicationRecord`, `PanoramicController`, `MediaAssetsController`, `operations_health_service.rb`, `DailyActivityReportService`, `panoramic_trail_service.rb`?**
  _High betweenness centrality (0.029) - this node is a cross-community bridge._
- **What connects `Companion Repositories & Their Roles`, `Cross-Tool Handoffs (Immediate Working Context)`, `System & Architecture Knowledge Graphs (`graphify`)` to the rest of the system?**
  _326 weakly-connected nodes found - possible documentation gaps or missing edges._
- **Should `Panoramic View: Media Publication Pipeline Cartography` be split into smaller, more focused modules?**
  _Cohesion score 0.05405405405405406 - nodes in this community are weakly interconnected._
- **Should `PipelineConfigService` be split into smaller, more focused modules?**
  _Cohesion score 0.06690140845070422 - nodes in this community are weakly interconnected._
- **Should `Subcommands` be split into smaller, more focused modules?**
  _Cohesion score 0.1111111111111111 - nodes in this community are weakly interconnected._