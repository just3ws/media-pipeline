# Graph Report - media-pipeline  (2026-11-09)

## Corpus Check
- 327 files · ~165,132 words
- Verdict: corpus is large enough that graph structure adds value.

## Summary
- 1704 nodes · 2277 edges · 276 communities (96 shown, 53 thin omitted)
- Extraction: 99% EXTRACTED · 1% INFERRED · 0% AMBIGUOUS · INFERRED: 20 edges (avg confidence: 0.85)
- Token cost: 0 input · 0 output

## Graph Freshness
- Built from commit: `46b414ea`
- Run `git rev-parse HEAD` and compare to check if the graph is stale.
- Run `graphify update .` after code changes (no API cost).

## Community Hubs (Navigation)
- Panoramic View Tracer Harness
- round_robin_publish_selector_service.rb
- PipelineConfigService
- Subcommands
- Media Pipeline Owner's Manual
- OperationsController
- properties
- enum
- PipelineStatusService
- ztranscribe_subsystem_health_service.rb
- properties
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
- MediaLaneFailure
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
- PublishDispatchJob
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
- .perform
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
- transcript_chunker_service.rb
- RTK.md
- .perform
- cadence_analyzer_service.rb
- GeolocationBackfillService
- GEMINI.md: Gemini CLI & Antigravity Project Guidance
- panoramic_trail_service.rb
- youtube_request_logger_service.rb
- properties
- MediaStaging
- telemetry
- required
- ApplicationController
- ScanIntakeQueuesJob
- Panoramic View Public Tracer
- RoundRobinPublishSelectorService
- MediaTarget
- AddYoutubeUploadSessionUrlToMediaAssets
- status.schema.json
- AddDefaultAudioLanguageToMediaTargets
- MediaEnrichmentSteps
- Media Pipeline Operations & Runbooks
- Mutations::UpdateMediaAsset
- Mutations::RetryAsset
- ApplicationJob
- AddTranscriptionPromptToMediaTargets
- AddMediaCancellationRequest
- Operator Cancellation and POSIX Signal Recovery Plan
- VideoReconciliationService
- .evaluate_policy
- Media Pipeline Architecture & System Boundaries
- Panoramic View calibration snapshots
- Service Administration
- media/README.md
- DashboardController
- MediaIdentityBackfillService
- AddMediaContentIdentity
- Panoramic View
- Lifecycle Gap Closure
- CanonicalTranscriptionStatusService
- properties
- quota
- AddTestOnlyToMediaTargets
- AddPanoramicPathDuration
- mp-panoramic
- hydrating
- PanoramicBpmnExporter
- processing
- PanoramicDiagramRenderer
- HydrateMediaAssetJob
- video_insert_calls_used
- MediaAssetEvent
- processed
- staged

## God Nodes (most connected - your core abstractions)
1. `MediaAsset` - 100 edges
2. `PipelineConfigService` - 59 edges
3. `env_val()` - 35 edges
4. `YoutubeClient` - 31 edges
5. `MediaTarget` - 27 edges
6. `YoutubeQuotaService` - 24 edges
7. `PanoramicFlowDefinition` - 23 edges
8. `MediaAssetsController` - 23 edges
9. `ScanIntakeQueuesJob` - 19 edges
10. `PanoramicRun` - 18 edges

## Surprising Connections (you probably didn't know these)
- `check_binaries()` --calls--> `PipelineConfigService`  [EXTRACTED]
  app/services/ztranscribe_subsystem_health_service.rb → app/services/pipeline_config_service.rb
- `fallback_target_id()` --references--> `MediaAsset`  [EXTRACTED]
  app/services/round_robin_publish_selector_service.rb → app/models/media_asset.rb
- `state_file()` --references--> `PipelineConfigService`  [EXTRACTED]
  app/services/round_robin_publish_selector_service.rb → app/services/pipeline_config_service.rb
- `log_file()` --references--> `PipelineConfigService`  [EXTRACTED]
  app/services/youtube_request_logger_service.rb → app/services/pipeline_config_service.rb
- `check_recent_telemetry()` --calls--> `MediaAssetEvent`  [EXTRACTED]
  app/services/ztranscribe_subsystem_health_service.rb → app/models/media_asset_event.rb

## Import Cycles
- None detected.

## Communities (276 total, 53 thin omitted)

### Community 0 - "Panoramic View Tracer Harness"
Cohesion: 0.06
Nodes (30): 1. Spatial Topology, 2. Temporal Lifecycle, 3. Telemetry and Evidence, 4. Failure and Recovery Invariants, Cancellation contract rollout, Content identity and duplication, Operational invariants, Panoramic View: Media Publication Pipeline Cartography (+22 more)

### Community 1 - "round_robin_publish_selector_service.rb"
Cohesion: 0.21
Nodes (10): default_targets_scope(), fallback_target_id(), next_candidate!(), peek_candidate(), recent_evaluations(), record_last_dispatched_target_id!(), select_candidate(), state_file() (+2 more)

### Community 2 - "PipelineConfigService"
Cohesion: 0.07
Nodes (28): daemon_statuses(), probe_http(), queue_metrics(), quota_metrics(), PipelineConfigService, StandardError, YoutubeClient, YoutubeClient::QuotaExceededError (+20 more)

### Community 3 - "Subcommands"
Cohesion: 0.11
Nodes (17): 10. `mp-verify`, 11. `mp-panoramic`, 12. `mp-playlists`, 13. `mp-languages`, 14. `mp-quota`, 1. `mp-status`, 2. `mp-reconcile`, 3. `mp-recover` (+9 more)

### Community 4 - "Media Pipeline Owner's Manual"
Cohesion: 0.15
Nodes (13): At a glance, Channel and playlist setup, Later implementation checklist, Launchd, services, ports, and URLs, Lifecycle invariants, Media Pipeline Owner's Manual, One-time authorization and access, Owner identity and project lineage (+5 more)

### Community 5 - "OperationsController"
Cohesion: 0.13
Nodes (8): OperationsController, format_size(), inspect_file(), load_companion_context(), parse_recording_date(), promote(), promote_all(), StagingPromotionService

### Community 6 - "properties"
Cohesion: 0.09
Nodes (22): minimum, type, type, type, properties, type, asset_count, elapsed_seconds (+14 more)

### Community 7 - "enum"
Cohesion: 0.06
Nodes (38): properties, required, type, maximum, minimum, type, enum, type (+30 more)

### Community 9 - "ztranscribe_subsystem_health_service.rb"
Cohesion: 0.20
Nodes (5): check(), check_binaries(), check_recent_telemetry(), determine_status(), status_summary()

### Community 10 - "properties"
Cohesion: 0.17
Nodes (12): minimum, type, minimum, type, minimum, type, blocked, failed (+4 more)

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
Cohesion: 0.07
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

### Community 27 - "MediaLaneFailure"
Cohesion: 0.24
Nodes (4): MediaLaneFailure, classify_archetype(), normalize_distribution(), PipelineClassifierService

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

### Community 71 - "Media Pipeline Workflow Map"
Cohesion: 0.15
Nodes (12): Active cancellation, Asset lifecycle and decision points, Duplicate intake and deliberate reprocessing, Failure paths and safety rules, Implementation map, Media Pipeline Workflow Map, Operator cancellation and interruption, Runtime sequence (+4 more)

### Community 75 - "post-commit"
Cohesion: 0.40
Nodes (4): post-commit script, GRAPHIFY_CHANGED, GRAPHIFY_REBUILD_LOG, PYTHONHASHSEED

### Community 150 - "env_val"
Cohesion: 0.06
Nodes (34): bind_host(), cloud_bases(), cloud_root_pattern(), cloud_root_patterns(), cooldown_state_file(), credentials_paths(), dehum_archive_dir(), dehum_root() (+26 more)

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
Nodes (19): required, type, stalled_assets, targets, items, items, type, items (+11 more)

### Community 162 - ".perform"
Cohesion: 0.16
Nodes (5): PublishMediaAssetJob, CanonicalTranscriptionEnqueueService, MediaContentIdentityService, PanoramicTrailService, YoutubeTitleSyncService

### Community 164 - "README.md"
Cohesion: 0.18
Nodes (5): Media Pipeline Entity-Relationship Diagram, State Machine Lifecycle, 1. Software & Code (GNU AGPLv3), 2. Documentation, Architecture & Schemas (CC BY-NC-SA 4.0), Licensing Terms

### Community 167 - ".payload"
Cohesion: 0.18
Nodes (3): BaseObject, Types, Types::QueryType

### Community 168 - "null"
Cohesion: 0.20
Nodes (14): type, error, reason, resets_at, target, title, video_id, type (+6 more)

### Community 169 - "AGENTS.md: Media Pipeline Agent Profile & Architecture"
Cohesion: 0.08
Nodes (23): 1. Place in the Ecosystem, 2. Where to Find Information & Context, 3. How to Get Help & Diagnostics, 4. Required Invariants & Ground Truth, 5. Background Jobs & Two-Lane Decoupled Workflow, 6. Pre-Commit Verification Contract, Agent guardrails for user-directed publication, AGENTS.md: Media Pipeline Agent Profile & Architecture (+15 more)

### Community 172 - "ephemerality_service.rb"
Cohesion: 0.57
Nodes (6): deduplicate_playlist_items!(), EphemeralityService, evergreen_asset?(), evergreen_video_ids_for(), extract_video_id(), reconcile!()

### Community 173 - "PanoramicController"
Cohesion: 0.17
Nodes (6): PanoramicController, PanoramicFlowRegistry, PanoramicFlowRegistry::UnknownFlow, StandardError, ZtranscribeSubsystemHealthService, ApplicationController

### Community 174 - "VideoTitleCurationService"
Cohesion: 0.10
Nodes (6): enrich_asset!(), RetroactiveEnrichmentService, VideoMetadataExtractor, VideoTitleCurationService, VideoTitleCurationService::Result, VideoTitleGenerator

### Community 175 - "audit_report"
Cohesion: 0.67
Nodes (3): audit_report(), safe_anchored_path?(), validate!()

### Community 176 - "MediaAssetsController"
Cohesion: 0.06
Nodes (18): MediaAssetsController, ValidateSyncStateJob, atomic_write(), generate_slug(), load_video_manifest!(), StandardError, register_in_video_assets(), remove_private_interviews!() (+10 more)

### Community 178 - "transcript_chunker_service.rb"
Cohesion: 0.09
Nodes (19): IntelligenceController, MediaAssetChunk, index_all_unindexed!(), index_asset!(), EmbeddingService, ask(), clean_output(), format_timestamp() (+11 more)

### Community 181 - ".perform"
Cohesion: 0.25
Nodes (4): EnrichMediaAssetJob, ProcessMediaAssetJob, ProcessMediaAssetJob::StagingDeferred, StagingDeferred

### Community 182 - "cadence_analyzer_service.rb"
Cohesion: 0.53
Nodes (5): analyze_asset(), CadenceAnalyzerService, cohort_summary(), compute_sentiment(), compute_themes()

### Community 185 - "GEMINI.md: Gemini CLI & Antigravity Project Guidance"
Cohesion: 0.22
Nodes (8): Ecosystem Context & Lateral Information Retrieval, GEMINI.md: Gemini CLI & Antigravity Project Guidance, How to Get Help & Diagnostics, How to Query Knowledge & Code Graphs, Non-Negotiable Canonical Entity Naming & Ground Truth, Required Project Context, The Ponytail Principle: Reducing Premature Technical Debt, Verification Gates & Quality Contracts

### Community 189 - "panoramic_trail_service.rb"
Cohesion: 0.10
Nodes (33): AhoyDashboardController, Ahoy::Event, Ahoy::Visit, ApplicationRecord, Base, PanoramicObservation, PanoramicRun, add_route_measurements!() (+25 more)

### Community 190 - "youtube_request_logger_service.rb"
Cohesion: 0.22
Nodes (12): append_entry(), each_line_reverse(), extract_params(), generate_optimization_insights(), has_close_calls?(), log_file(), log_request(), read_entries() (+4 more)

### Community 191 - "properties"
Cohesion: 0.15
Nodes (13): type, type, properties, host, port, recent_events, service, timestamp (+5 more)

### Community 199 - "MediaStaging"
Cohesion: 0.26
Nodes (3): MediaStaging, MediaStaging::StagingDeferred, StandardError

### Community 200 - "telemetry"
Cohesion: 0.20
Nodes (10): type, type, collector_online, endpoint, telemetry, properties, required, type (+2 more)

### Community 201 - "required"
Cohesion: 0.20
Nodes (10): required, host, port, queues, quota, recent_events, service, targets (+2 more)

### Community 202 - "ApplicationController"
Cohesion: 0.07
Nodes (10): ApiController, ApplicationController, Base, GraphqlController, LiveStreamController, MediaPipelineSchema, CreatePanoramicRunMeasurements, ActivateMediaPublicationV2 (+2 more)

### Community 203 - "ScanIntakeQueuesJob"
Cohesion: 0.06
Nodes (15): Admin, Admin::OperationsController, Mutations, Mutations::TriggerScan, BaseMutation, EphemeralitySweepJob, ScanIntakeQueuesJob, CloudStagingService (+7 more)

### Community 204 - "Panoramic View Public Tracer"
Cohesion: 0.20
Nodes (10): Dashboard layout, Evidence limits, Panoramic View Public Tracer, Public playlist, Purpose, Quota and public disclosure, Run procedure, Separate control execution: November 2, 2026 (+2 more)

### Community 205 - "RoundRobinPublishSelectorService"
Cohesion: 0.16
Nodes (13): audit_recent(), empty_report(), PanoramicMultiPlaylistVerifier, PanoramicMultiPlaylistVerifier::SequenceViolation, StandardError, verify_sequence(), audit_configuration(), PanoramicSequenceSchedulerVerifier (+5 more)

### Community 206 - "MediaTarget"
Cohesion: 0.10
Nodes (8): Mutations, Mutations::SyncTargets, BaseMutation, MediaTarget, LegacyMigrationService, storage_conventions_report(), TargetSyncService, AddMediaAssetsCountToMediaTargets

### Community 210 - "status.schema.json"
Cohesion: 0.33
Nodes (5): description, $id, $schema, title, type

### Community 214 - "Media Pipeline Operations & Runbooks"
Cohesion: 0.29
Nodes (6): 1. YouTube Quota Cooldown, 2. Retrying Failed Jobs, Database Backups, Failure Redress, Media Pipeline Operations & Runbooks, Panoramic View operations

### Community 215 - "Mutations::UpdateMediaAsset"
Cohesion: 0.40
Nodes (3): Mutations, Mutations::UpdateMediaAsset, BaseMutation

### Community 216 - "Mutations::RetryAsset"
Cohesion: 0.40
Nodes (3): Mutations, Mutations::RetryAsset, BaseMutation

### Community 219 - "ApplicationJob"
Cohesion: 0.20
Nodes (5): ApplicationJob, Base, IndexMediaAssetsJob, MaintenanceVacuumJob, AssetVectorIndexService

### Community 229 - "Operator Cancellation and POSIX Signal Recovery Plan"
Cohesion: 0.13
Nodes (14): 1. Preserve source identity and clarify residency, 2. Add explicit, reversible operator cancellation, 3. Define POSIX signal handling and recovery, 4. Make Panoramic View represent dispositions accurately, 5. Apply cancellation to the confirmed throwaway recordings, Acceptance checks, Activation update, Backfill and recovery follow-up (+6 more)

### Community 234 - "Media Pipeline Architecture & System Boundaries"
Cohesion: 0.40
Nodes (4): 1. Clean System Boundaries, 2. Telemetry and Golden Signals, 3. Storage Hierarchy and Zero Disk Waste, Media Pipeline Architecture & System Boundaries

### Community 237 - "Service Administration"
Cohesion: 0.25
Nodes (8): Health and Video Reconciliation, Launchd Daemon, Local storage release check, Nginx Vhost, Publication and transcript completion, Publication batch preflight, Service Administration, Worker exit during a YouTube upload

### Community 249 - "Panoramic View"
Cohesion: 0.40
Nodes (4): Calibrate before setting targets, Interpret identifiers and outcomes, Panoramic View, Read workflow evidence

### Community 250 - "Lifecycle Gap Closure"
Cohesion: 0.50
Nodes (3): Active cancellation implementation, Delivered work, Lifecycle Gap Closure

### Community 252 - "properties"
Cohesion: 0.11
Nodes (18): minimum, type, type, daily_budget, in_cooldown, remaining_units, spent_today, video_insert_calls_remaining (+10 more)

### Community 253 - "quota"
Cohesion: 0.50
Nodes (4): quota, required, type, in_cooldown

### Community 258 - "hydrating"
Cohesion: 0.67
Nodes (3): minimum, type, hydrating

### Community 260 - "processing"
Cohesion: 0.67
Nodes (3): minimum, type, processing

### Community 273 - "video_insert_calls_used"
Cohesion: 0.67
Nodes (3): video_insert_calls_used, minimum, type

### Community 275 - "MediaAssetEvent"
Cohesion: 0.16
Nodes (7): MediaAssetEvent, MediaAssetVersion, OperationsHealthService, derive_checkpoint_durations!(), fetch(), recent(), current_work_health_items()

### Community 280 - "processed"
Cohesion: 0.67
Nodes (3): minimum, type, processed

### Community 281 - "staged"
Cohesion: 0.67
Nodes (3): staged, minimum, type

## Knowledge Gaps
- **320 isolated node(s):** `RetroactiveEnrichmentService`, `CadenceAnalyzerService`, `ApplicationHelper`, `1. Spatial Topology`, `2. Temporal Lifecycle` (+315 more)
  These have ≤1 connection - possible missing edges or undocumented components. (Counts symbols only; 828 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)
- **53 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `MediaAsset` connect `MediaAsset` to `round_robin_publish_selector_service.rb`, `PipelineConfigService`, `OperationsController`, `PipelineStatusService`, `HydrateMediaAssetJob`, `MediaAssetEvent`, `PipelineInventoryService`, `MediaRecoveryService`, `.perform`, `.payload`, `ephemerality_service.rb`, `VideoTitleCurationService`, `MediaAssetsController`, `transcript_chunker_service.rb`, `.perform`, `GeolocationBackfillService`, `panoramic_trail_service.rb`, `PublishDispatchJob`, `ScanIntakeQueuesJob`, `RoundRobinPublishSelectorService`, `MediaTarget`, `Mutations::UpdateMediaAsset`, `Mutations::RetryAsset`, `ApplicationJob`, `VideoReconciliationService`, `DashboardController`, `MediaIdentityBackfillService`?**
  _High betweenness centrality (0.105) - this node is a cross-community bridge._
- **Why does `PipelineConfigService` connect `PipelineConfigService` to `round_robin_publish_selector_service.rb`, `.perform`, `OperationsController`, `PublishDispatchJob`, `MediaStaging`, `PipelineStatusService`, `.payload`, `ztranscribe_subsystem_health_service.rb`, `ScanIntakeQueuesJob`, `GoogleDriveClient`, `HydrateMediaAssetJob`, `RoundRobinPublishSelectorService`, `VideoTitleCurationService`, `MediaAsset`, `pipeline_config_service.rb`, `MediaEnrichmentSteps`, `PipelineInventoryService`, `youtube_request_logger_service.rb`?**
  _High betweenness centrality (0.089) - this node is a cross-community bridge._
- **Why does `PanoramicFlowRegistry` connect `PanoramicController` to `.compare`, `.report`, `PanoramicFlowDefinition`, `panoramic_trail_service.rb`?**
  _High betweenness centrality (0.032) - this node is a cross-community bridge._
- **What connects `RetroactiveEnrichmentService`, `CadenceAnalyzerService`, `ApplicationHelper` to the rest of the system?**
  _320 weakly-connected nodes found - possible documentation gaps or missing edges._
- **Should `Panoramic View Tracer Harness` be split into smaller, more focused modules?**
  _Cohesion score 0.06060606060606061 - nodes in this community are weakly interconnected._
- **Should `PipelineConfigService` be split into smaller, more focused modules?**
  _Cohesion score 0.07355769230769231 - nodes in this community are weakly interconnected._
- **Should `Subcommands` be split into smaller, more focused modules?**
  _Cohesion score 0.1111111111111111 - nodes in this community are weakly interconnected._