# Graph Report - media-pipeline  (2026-11-03)

## Corpus Check
- 311 files · ~144,272 words
- Verdict: corpus is large enough that graph structure adds value.

## Summary
- 1583 nodes · 2057 edges · 266 communities (86 shown, 61 thin omitted)
- Extraction: 99% EXTRACTED · 1% INFERRED · 0% AMBIGUOUS · INFERRED: 16 edges (avg confidence: 0.85)
- Token cost: 0 input · 0 output

## Graph Freshness
- Built from commit: `0e974cbb`
- Run `git rev-parse HEAD` and compare to check if the graph is stale.
- Run `graphify update .` after code changes (no API cost).

## Community Hubs (Navigation)
- Panoramic View Tracer Harness
- MediaStaging
- PipelineConfigService
- Subcommands
- mp-service
- StagingPromotionService
- properties
- properties
- PipelineStatusService
- MediaAssetEvent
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
- .perform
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
- Media Pipeline Operations & Runbooks
- media_pipeline_coordinated_copy.swift
- PanoramicFlowDefinition
- Media Publication Pipeline
- ScanIntakeQueuesJob
- post-checkout
- SoundAboveCurriculumService
- required
- telemetry
- MediaRecoveryService
- README.md
- Types::QueryType
- null
- AGENTS.md: Media Pipeline Agent Profile & Architecture
- AddEvergreenToMediaAssets
- ephemerality_service.rb
- .compare
- VideoTitleCurationService
- audit_report
- MediaAssetsController
- operations_health_service.rb
- RTK.md
- SiteSyncService
- cadence_analyzer_service.rb
- GeolocationBackfillService
- GEMINI.md: Gemini CLI & Antigravity Project Guidance
- panoramic_trail_service.rb
- youtube_request_logger_service.rb
- required
- EnrichMediaAssetJob
- PublishDispatchJob
- OperationsController
- MediaPipelineSchema
- ApplicationJob
- Panoramic View Public Tracer
- .handle_tool_call
- Licensing Terms
- AddYoutubeUploadSessionUrlToMediaAssets
- DashboardController
- site_sync_service.rb
- VideoReconciliationService
- CanonicalTranscriptionEnqueueService
- Mutations::UpdateMediaAsset
- .report
- PanoramicController
- MediaEnrichmentSteps
- AddTranscriptionPromptToMediaTargets
- AddMediaCancellationRequest
- Operator Cancellation and POSIX Signal Recovery Plan
- properties
- YoutubeTitleSyncService
- Mutations::RetryAsset
- .sync
- pipeline_classifier_service.rb
- PanoramicBpmnExporter
- Panoramic View calibration snapshots
- ApplicationJob
- media/README.md
- .evaluate_policy
- MediaIdentityBackfillService
- ApplicationRecord
- AddMediaContentIdentity
- Panoramic View
- Lifecycle Gap Closure
- BaseMutation
- quota
- AddTestOnlyToMediaTargets
- AddPanoramicPathDuration
- mp-panoramic
- Base
- AddMediaAssetsCountToMediaTargets
- MediaContentIdentityService

## God Nodes (most connected - your core abstractions)
1. `MediaAsset` - 94 edges
2. `PipelineConfigService` - 48 edges
3. `env_val()` - 35 edges
4. `YoutubeClient` - 29 edges
5. `MediaTarget` - 24 edges
6. `MediaAssetsController` - 22 edges
7. `ScanIntakeQueuesJob` - 19 edges
8. `YoutubeQuotaService` - 18 edges
9. `SentimentInsightClassifierService` - 18 edges
10. `PipelineStatusService` - 18 edges

## Surprising Connections (you probably didn't know these)
- `queue_metrics()` --references--> `PipelineConfigService`  [EXTRACTED]
  app/services/operations_health_service.rb → app/services/pipeline_config_service.rb
- `log_file()` --calls--> `PipelineConfigService`  [EXTRACTED]
  app/services/youtube_request_logger_service.rb → app/services/pipeline_config_service.rb
- `quota_metrics()` --references--> `YoutubeQuotaService`  [EXTRACTED]
  app/services/operations_health_service.rb → app/services/youtube_quota_service.rb
- `EnrichMediaAssetJob` --mixes_in--> `MediaStaging`  [EXTRACTED]
  app/jobs/enrich_media_asset_job.rb → app/jobs/concerns/media_staging.rb
- `HydrateMediaAssetJob` --mixes_in--> `MediaStaging`  [EXTRACTED]
  app/jobs/hydrate_media_asset_job.rb → app/jobs/concerns/media_staging.rb

## Import Cycles
- None detected.

## Communities (266 total, 61 thin omitted)

### Community 0 - "Panoramic View Tracer Harness"
Cohesion: 0.06
Nodes (30): 1. Spatial Topology, 2. Temporal Lifecycle, 3. Telemetry and Evidence, 4. Failure and Recovery Invariants, Cancellation contract rollout, Content identity and duplication, Operational invariants, Panoramic View: Media Publication Pipeline Cartography (+22 more)

### Community 1 - "MediaStaging"
Cohesion: 0.27
Nodes (3): MediaStaging, MediaStaging::StagingDeferred, StandardError

### Community 2 - "PipelineConfigService"
Cohesion: 0.08
Nodes (21): ApiController, PipelineConfigService, StandardError, YoutubeClient, YoutubeClient::QuotaExceededError, YoutubeClient::UploadSessionExpiredError, can_afford?(), clear_cooldown!() (+13 more)

### Community 3 - "Subcommands"
Cohesion: 0.13
Nodes (14): 10. `mp-verify`, 11. `mp-panoramic`, 1. `mp-status`, 2. `mp-reconcile`, 3. `mp-recover`, 4. `mp-titles`, 5. `mp-scan`, 6. `mp-sync` (+6 more)

### Community 4 - "mp-service"
Cohesion: 0.47
Nodes (11): mp-service script, check_status(), get_uid(), install_service(), restart_service(), run_doctor(), show_help(), show_logs() (+3 more)

### Community 5 - "StagingPromotionService"
Cohesion: 0.19
Nodes (7): format_size(), inspect_file(), load_companion_context(), parse_recording_date(), promote(), promote_all(), StagingPromotionService

### Community 6 - "properties"
Cohesion: 0.10
Nodes (20): minimum, type, type, type, properties, type, asset_count, elapsed_seconds (+12 more)

### Community 7 - "properties"
Cohesion: 0.07
Nodes (28): properties, required, type, maximum, minimum, type, enum, type (+20 more)

### Community 9 - "MediaAssetEvent"
Cohesion: 0.24
Nodes (5): MediaAssetEvent, derive_checkpoint_durations!(), fetch(), recent(), current_work_health_items()

### Community 10 - "enum"
Cohesion: 0.07
Nodes (36): minimum, type, minimum, type, minimum, type, minimum, type (+28 more)

### Community 11 - "2. Core Operational Tenets"
Cohesion: 0.11
Nodes (17): 1. Executive Summary & Purpose, 2. Core Operational Tenets, 3. System Context & Component Topology, 4. Key Publishing Tracks & Content Calibration, 5. Non-Negotiable Engineering Constraints, Content identity and explicit reprocessing, Lifecycle administration contract, Media Pipeline System: Purpose Specification & Core Mission (+9 more)

### Community 14 - "mp-svc"
Cohesion: 0.47
Nodes (11): mp-svc script, check_status(), get_uid(), install_service(), restart_service(), run_doctor(), show_help(), show_logs() (+3 more)

### Community 15 - "4. Key Logic Contracts & Edge Case Defenses"
Cohesion: 0.15
Nodes (12): 1. Architectural Blueprint & Scripts Overview, 1. In-Flight Upload Stability Guard, 2. Directory & Queue Topology (Maildir Discipline), 2. Upstream YouTube Quota Management and Cooldown, 3. Self-Healing Process Liveness and Stranded File Recovery, 3. Substate Lifecycle & State Machine, 4. Key Logic Contracts & Edge Case Defenses, 4. Zero Permanent Local Footprint Eviction (+4 more)

### Community 16 - "MediaAsset"
Cohesion: 0.07
Nodes (5): MediaAsset, ApplicationRecord, find_asset(), find_asset(), find_asset()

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

### Community 27 - ".perform"
Cohesion: 0.21
Nodes (5): MediaLaneFailure, PublishMediaAssetJob, ApplicationJob, PanoramicTrailService, PipelineClassifierService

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
Cohesion: 0.21
Nodes (4): MediaTarget, ApplicationRecord, LegacyMigrationService, storage_conventions_report()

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

### Community 153 - "Media Pipeline Operations & Runbooks"
Cohesion: 0.17
Nodes (11): 1. YouTube Quota Cooldown, 2. Retrying Failed Jobs, Database Backups, Failure Redress, Health and Video Reconciliation, Launchd Daemon, Media Pipeline Operations & Runbooks, Nginx Vhost (+3 more)

### Community 154 - "media_pipeline_coordinated_copy.swift"
Cohesion: 0.25
Nodes (8): CopyFailure, fail(), CustomStringConvertible, Darwin, Error, Foundation, Never, String

### Community 155 - "PanoramicFlowDefinition"
Cohesion: 0.12
Nodes (5): PanoramicFlowDefinition, default(), definitions(), fetch(), for_target()

### Community 156 - "Media Publication Pipeline"
Cohesion: 0.22
Nodes (9): Architectural Topology, Documentation, Git Hooks, Key Capabilities, Media Publication Pipeline, Quality Gates, Linters, and Git Hooks, Running Quality Gates, Target Playlists (+1 more)

### Community 157 - "ScanIntakeQueuesJob"
Cohesion: 0.05
Nodes (19): Admin, Admin::OperationsController, ApplicationController, Base, LiveStreamController, Mutations, Mutations::TriggerScan, BaseMutation (+11 more)

### Community 158 - "post-checkout"
Cohesion: 0.50
Nodes (3): post-checkout script, GRAPHIFY_REBUILD_LOG, PYTHONHASHSEED

### Community 161 - "required"
Cohesion: 0.12
Nodes (19): required, type, recent_events, stalled_assets, items, type, items, type (+11 more)

### Community 162 - "telemetry"
Cohesion: 0.20
Nodes (10): type, type, collector_online, endpoint, telemetry, properties, required, type (+2 more)

### Community 164 - "README.md"
Cohesion: 0.18
Nodes (6): 1. Clean System Boundaries, 2. Telemetry and Golden Signals, 3. Storage Hierarchy and Zero Disk Waste, Media Pipeline Architecture & System Boundaries, Media Pipeline Entity-Relationship Diagram, State Machine Lifecycle

### Community 167 - "Types::QueryType"
Cohesion: 0.25
Nodes (3): BaseObject, Types, Types::QueryType

### Community 168 - "null"
Cohesion: 0.22
Nodes (13): type, error, resets_at, target, title, video_id, type, type (+5 more)

### Community 169 - "AGENTS.md: Media Pipeline Agent Profile & Architecture"
Cohesion: 0.09
Nodes (22): 1. Place in the Ecosystem, 2. Where to Find Information & Context, 3. How to Get Help & Diagnostics, 4. Required Invariants & Ground Truth, 5. Background Jobs & Two-Lane Decoupled Workflow, 6. Pre-Commit Verification Contract, AGENTS.md: Media Pipeline Agent Profile & Architecture, AI Agent stdio Protocol (MCP) (+14 more)

### Community 172 - "ephemerality_service.rb"
Cohesion: 0.57
Nodes (6): deduplicate_playlist_items!(), EphemeralityService, evergreen_asset?(), evergreen_video_ids_for(), extract_video_id(), reconcile!()

### Community 173 - ".compare"
Cohesion: 0.15
Nodes (9): PanoramicSloEvaluation, ApplicationRecord, PanoramicComparisonService, PanoramicComparisonService::IncompatibleRuns, StandardError, PanoramicFlowRegistry, PanoramicFlowRegistry::UnknownFlow, StandardError (+1 more)

### Community 174 - "VideoTitleCurationService"
Cohesion: 0.10
Nodes (6): enrich_asset!(), RetroactiveEnrichmentService, VideoMetadataExtractor, VideoTitleCurationService, VideoTitleCurationService::Result, VideoTitleGenerator

### Community 175 - "audit_report"
Cohesion: 0.67
Nodes (3): audit_report(), safe_anchored_path?(), validate!()

### Community 176 - "MediaAssetsController"
Cohesion: 0.07
Nodes (5): MediaAssetsController, ApplicationController, ValidateSyncStateJob, MediaInterruptionRecoveryService, SyncValidatorService

### Community 178 - "operations_health_service.rb"
Cohesion: 0.06
Nodes (22): AhoyDashboardController, IntelligenceController, Ahoy::Event, Ahoy::Visit, ApplicationRecord, Base, MediaAssetChunk, MediaAssetVersion (+14 more)

### Community 181 - "SiteSyncService"
Cohesion: 0.24
Nodes (3): StandardError, SiteSyncService, SiteSyncService::SyncError

### Community 182 - "cadence_analyzer_service.rb"
Cohesion: 0.53
Nodes (5): analyze_asset(), CadenceAnalyzerService, cohort_summary(), compute_sentiment(), compute_themes()

### Community 185 - "GEMINI.md: Gemini CLI & Antigravity Project Guidance"
Cohesion: 0.22
Nodes (8): Ecosystem Context & Lateral Information Retrieval, GEMINI.md: Gemini CLI & Antigravity Project Guidance, How to Get Help & Diagnostics, How to Query Knowledge & Code Graphs, Non-Negotiable Canonical Entity Naming & Ground Truth, Required Project Context, The Ponytail Principle: Reducing Premature Technical Debt, Verification Gates & Quality Contracts

### Community 189 - "panoramic_trail_service.rb"
Cohesion: 0.14
Nodes (22): PanoramicObservation, ApplicationRecord, PanoramicRun, ApplicationRecord, add_route_measurements!(), attach_trace_context(), base_attributes(), checkpoint_attempt() (+14 more)

### Community 190 - "youtube_request_logger_service.rb"
Cohesion: 0.22
Nodes (12): append_entry(), each_line_reverse(), extract_params(), generate_optimization_insights(), has_close_calls?(), log_file(), log_request(), read_entries() (+4 more)

### Community 191 - "required"
Cohesion: 0.12
Nodes (15): description, $id, required, $schema, title, type, host, port (+7 more)

### Community 199 - "EnrichMediaAssetJob"
Cohesion: 0.20
Nodes (6): EnrichMediaAssetJob, ApplicationJob, ProcessMediaAssetJob, ProcessMediaAssetJob::StagingDeferred, ApplicationJob, StagingDeferred

### Community 202 - "MediaPipelineSchema"
Cohesion: 0.12
Nodes (5): GraphqlController, MediaPipelineSchema, CreatePanoramicRunMeasurements, ActivateMediaPublicationV2, Schema

### Community 203 - "ApplicationJob"
Cohesion: 0.09
Nodes (15): ApplicationJob, EphemeralitySweepJob, IndexMediaAssetsJob, MaintenanceVacuumJob, PanoramicSloEvaluationJob, AssetVectorIndexService, index_all_unindexed!(), index_asset!() (+7 more)

### Community 204 - "Panoramic View Public Tracer"
Cohesion: 0.20
Nodes (10): Dashboard layout, Evidence limits, Panoramic View Public Tracer, Public playlist, Purpose, Quota and public disclosure, Run procedure, Separate control execution: November 2, 2026 (+2 more)

### Community 206 - "Licensing Terms"
Cohesion: 0.50
Nodes (3): 1. Software & Code (GNU AGPLv3), 2. Documentation, Architecture & Schemas (CC BY-NC-SA 4.0), Licensing Terms

### Community 212 - "site_sync_service.rb"
Cohesion: 0.50
Nodes (7): atomic_write(), generate_slug(), load_video_manifest!(), register_in_video_assets(), save_transcript_dossier(), sync_asset!(), with_sync_lock()

### Community 215 - "Mutations::UpdateMediaAsset"
Cohesion: 0.40
Nodes (3): Mutations, Mutations::UpdateMediaAsset, BaseMutation

### Community 229 - "Operator Cancellation and POSIX Signal Recovery Plan"
Cohesion: 0.13
Nodes (14): 1. Preserve source identity and clarify residency, 2. Add explicit, reversible operator cancellation, 3. Define POSIX signal handling and recovery, 4. Make Panoramic View represent dispositions accurately, 5. Apply cancellation to the confirmed throwaway recordings, Acceptance checks, Activation update, Backfill and recovery follow-up (+6 more)

### Community 230 - "properties"
Cohesion: 0.15
Nodes (13): type, type, properties, host, port, service, targets, timestamp (+5 more)

### Community 232 - "Mutations::RetryAsset"
Cohesion: 0.40
Nodes (3): Mutations, Mutations::RetryAsset, BaseMutation

### Community 233 - ".sync"
Cohesion: 0.20
Nodes (4): Mutations, Mutations::SyncTargets, BaseMutation, TargetSyncService

### Community 249 - "Panoramic View"
Cohesion: 0.40
Nodes (4): Calibrate before setting targets, Interpret identifiers and outcomes, Panoramic View, Read workflow evidence

### Community 250 - "Lifecycle Gap Closure"
Cohesion: 0.50
Nodes (3): Active cancellation implementation, Delivered work, Lifecycle Gap Closure

### Community 252 - "quota"
Cohesion: 0.25
Nodes (8): type, in_cooldown, quota, reason, properties, required, type, in_cooldown

## Knowledge Gaps
- **291 isolated node(s):** `Delivered work`, `Active cancellation implementation`, `RetroactiveEnrichmentService`, `CadenceAnalyzerService`, `ApplicationHelper` (+286 more)
  These have ≤1 connection - possible missing edges or undocumented components. (Counts symbols only; 777 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)
- **61 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `MediaAsset` connect `MediaAsset` to `PipelineConfigService`, `StagingPromotionService`, `PipelineStatusService`, `MediaAssetEvent`, `PipelineInventoryService`, `.perform`, `ScanIntakeQueuesJob`, `MediaRecoveryService`, `Types::QueryType`, `ephemerality_service.rb`, `VideoTitleCurationService`, `MediaAssetsController`, `operations_health_service.rb`, `SiteSyncService`, `GeolocationBackfillService`, `MediaTarget`, `EnrichMediaAssetJob`, `PublishDispatchJob`, `OperationsController`, `ApplicationJob`, `.handle_tool_call`, `DashboardController`, `VideoReconciliationService`, `Mutations::UpdateMediaAsset`, `Mutations::RetryAsset`, `MediaIdentityBackfillService`?**
  _High betweenness centrality (0.091) - this node is a cross-community bridge._
- **Why does `PipelineConfigService` connect `PipelineConfigService` to `MediaEnrichmentSteps`, `MediaStaging`, `StagingPromotionService`, `PipelineStatusService`, `OperationsController`, `PublishDispatchJob`, `GoogleDriveClient`, `.handle_tool_call`, `VideoTitleCurationService`, `MediaAssetsController`, `operations_health_service.rb`, `pipeline_config_service.rb`, `CanonicalTranscriptionEnqueueService`, `PipelineInventoryService`, `.perform`, `ScanIntakeQueuesJob`, `youtube_request_logger_service.rb`?**
  _High betweenness centrality (0.086) - this node is a cross-community bridge._
- **Why does `MediaAssetEvent` connect `MediaAssetEvent` to `PipelineStatusService`, `MediaAssetsController`, `operations_health_service.rb`, `PanoramicController`, `panoramic_trail_service.rb`?**
  _High betweenness centrality (0.026) - this node is a cross-community bridge._
- **What connects `Delivered work`, `Active cancellation implementation`, `RetroactiveEnrichmentService` to the rest of the system?**
  _291 weakly-connected nodes found - possible documentation gaps or missing edges._
- **Should `Panoramic View Tracer Harness` be split into smaller, more focused modules?**
  _Cohesion score 0.06060606060606061 - nodes in this community are weakly interconnected._
- **Should `PipelineConfigService` be split into smaller, more focused modules?**
  _Cohesion score 0.07743496672716274 - nodes in this community are weakly interconnected._
- **Should `Subcommands` be split into smaller, more focused modules?**
  _Cohesion score 0.13333333333333333 - nodes in this community are weakly interconnected._