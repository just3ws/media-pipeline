# Graph Report - media-pipeline  (2026-11-07)

## Corpus Check
- 317 files · ~155,202 words
- Verdict: corpus is large enough that graph structure adds value.

## Summary
- 1635 nodes · 2172 edges · 252 communities (83 shown, 46 thin omitted)
- Extraction: 99% EXTRACTED · 1% INFERRED · 0% AMBIGUOUS · INFERRED: 20 edges (avg confidence: 0.85)
- Token cost: 0 input · 0 output

## Graph Freshness
- Built from commit: `1e68cb2b`
- Run `git rev-parse HEAD` and compare to check if the graph is stale.
- Run `graphify update .` after code changes (no API cost).

## Community Hubs (Navigation)
- Panoramic View Tracer Harness
- items
- PipelineConfigService
- Subcommands
- Media Pipeline Owner's Manual
- MediaTarget
- properties
- properties
- PipelineStatusService
- find_asset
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
- MediaStaging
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
- Media Pipeline Architecture & System Boundaries
- Media Pipeline Workflow Map
- mp-verify
- post-commit
- pre-commit
- pre-push
- env_val
- Panoramic Workflow Comparison, SLI Collection, and SLOs
- media_pipeline_coordinated_copy.swift
- PanoramicFlowDefinition
- Media Publication Pipeline
- ScanIntakeQueuesJob
- post-checkout
- SoundAboveCurriculumService
- required
- pipeline_classifier_service.rb
- MediaRecoveryService
- README.md
- Types::QueryType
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
- .perform
- cadence_analyzer_service.rb
- GeolocationBackfillService
- GEMINI.md: Gemini CLI & Antigravity Project Guidance
- panoramic_trail_service.rb
- youtube_request_logger_service.rb
- properties
- ApplicationJob
- ApplicationController
- video_insert_calls_used
- .execute
- HydrateMediaAssetJob
- Panoramic View Public Tracer
- AddYoutubeUploadSessionUrlToMediaAssets
- AddDefaultAudioLanguageToMediaTargets
- Mutations::UpdateMediaAsset
- AddTranscriptionPromptToMediaTargets
- AddMediaCancellationRequest
- Operator Cancellation and POSIX Signal Recovery Plan
- Panoramic View calibration snapshots
- Service Administration
- media/README.md
- MediaIdentityBackfillService
- AddMediaContentIdentity
- Panoramic View
- Lifecycle Gap Closure
- MediaEnrichmentSteps
- properties
- AddTestOnlyToMediaTargets
- AddPanoramicPathDuration
- mp-panoramic
- Media Pipeline Operations & Runbooks
- Mutations::RetryAsset

## God Nodes (most connected - your core abstractions)
1. `MediaAsset` - 97 edges
2. `PipelineConfigService` - 55 edges
3. `env_val()` - 35 edges
4. `YoutubeClient` - 31 edges
5. `YoutubeQuotaService` - 24 edges
6. `MediaTarget` - 24 edges
7. `MediaAssetsController` - 23 edges
8. `ScanIntakeQueuesJob` - 19 edges
9. `PanoramicRun` - 18 edges
10. `SentimentInsightClassifierService` - 18 edges

## Surprising Connections (you probably didn't know these)
- `queue_metrics()` --references--> `PipelineConfigService`  [EXTRACTED]
  app/services/operations_health_service.rb → app/services/pipeline_config_service.rb
- `log_file()` --references--> `PipelineConfigService`  [EXTRACTED]
  app/services/youtube_request_logger_service.rb → app/services/pipeline_config_service.rb
- `quota_metrics()` --references--> `YoutubeQuotaService`  [EXTRACTED]
  app/services/operations_health_service.rb → app/services/youtube_quota_service.rb
- `daemon_statuses()` --references--> `PipelineConfigService`  [EXTRACTED]
  app/services/operations_health_service.rb → app/services/pipeline_config_service.rb
- `enrich_asset!()` --references--> `PipelineConfigService`  [EXTRACTED]
  app/services/retroactive_enrichment_service.rb → app/services/pipeline_config_service.rb

## Import Cycles
- None detected.

## Communities (252 total, 46 thin omitted)

### Community 0 - "Panoramic View Tracer Harness"
Cohesion: 0.06
Nodes (30): 1. Spatial Topology, 2. Temporal Lifecycle, 3. Telemetry and Evidence, 4. Failure and Recovery Invariants, Cancellation contract rollout, Content identity and duplication, Operational invariants, Panoramic View: Media Publication Pipeline Cartography (+22 more)

### Community 1 - "items"
Cohesion: 0.20
Nodes (10): type, recent_events, stalled_assets, targets, items, type, items, type (+2 more)

### Community 2 - "PipelineConfigService"
Cohesion: 0.06
Nodes (30): PublishMediaAssetJob, CanonicalTranscriptionEnqueueService, EphemeralityService, MediaContentIdentityService, PanoramicTrailService, PipelineConfigService, StandardError, YoutubeClient (+22 more)

### Community 3 - "Subcommands"
Cohesion: 0.11
Nodes (17): 10. `mp-verify`, 11. `mp-panoramic`, 12. `mp-playlists`, 13. `mp-languages`, 14. `mp-quota`, 1. `mp-status`, 2. `mp-reconcile`, 3. `mp-recover` (+9 more)

### Community 4 - "Media Pipeline Owner's Manual"
Cohesion: 0.15
Nodes (13): At a glance, Channel and playlist setup, Later implementation checklist, Launchd, services, ports, and URLs, Lifecycle invariants, Media Pipeline Owner's Manual, One-time authorization and access, Owner identity and project lineage (+5 more)

### Community 5 - "MediaTarget"
Cohesion: 0.05
Nodes (17): OperationsController, Mutations, Mutations::SyncTargets, BaseMutation, MediaTarget, LegacyMigrationService, storage_conventions_report(), format_size() (+9 more)

### Community 6 - "properties"
Cohesion: 0.10
Nodes (20): minimum, type, type, type, properties, type, asset_count, elapsed_seconds (+12 more)

### Community 7 - "properties"
Cohesion: 0.07
Nodes (28): properties, required, type, maximum, minimum, type, enum, type (+20 more)

### Community 9 - "find_asset"
Cohesion: 0.20
Nodes (3): find_asset(), find_asset(), find_asset()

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

### Community 27 - "MediaStaging"
Cohesion: 0.26
Nodes (3): MediaStaging, MediaStaging::StagingDeferred, StandardError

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

### Community 70 - "Media Pipeline Architecture & System Boundaries"
Cohesion: 0.40
Nodes (4): 1. Clean System Boundaries, 2. Telemetry and Golden Signals, 3. Storage Hierarchy and Zero Disk Waste, Media Pipeline Architecture & System Boundaries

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

### Community 154 - "media_pipeline_coordinated_copy.swift"
Cohesion: 0.25
Nodes (8): CopyFailure, fail(), CustomStringConvertible, Darwin, Error, Foundation, Never, String

### Community 155 - "PanoramicFlowDefinition"
Cohesion: 0.12
Nodes (5): PanoramicFlowDefinition, default(), definitions(), fetch(), for_target()

### Community 156 - "Media Publication Pipeline"
Cohesion: 0.20
Nodes (10): Architectural Topology, Documentation, Git Hooks, Key Capabilities, Media Publication Pipeline, Platform version, Quality Gates, Linters, and Git Hooks, Running Quality Gates (+2 more)

### Community 157 - "ScanIntakeQueuesJob"
Cohesion: 0.06
Nodes (16): Admin, Admin::OperationsController, Mutations, Mutations::TriggerScan, BaseMutation, PublishDispatchJob, ScanIntakeQueuesJob, CloudStagingService (+8 more)

### Community 158 - "post-checkout"
Cohesion: 0.50
Nodes (3): post-checkout script, GRAPHIFY_REBUILD_LOG, PYTHONHASHSEED

### Community 161 - "required"
Cohesion: 0.18
Nodes (11): required, asset_count, elapsed_seconds, filename, id, playlist_id, series_name, slug (+3 more)

### Community 162 - "pipeline_classifier_service.rb"
Cohesion: 0.50
Nodes (3): classify_archetype(), normalize_distribution(), PipelineClassifierService

### Community 164 - "README.md"
Cohesion: 0.18
Nodes (5): Media Pipeline Entity-Relationship Diagram, State Machine Lifecycle, 1. Software & Code (GNU AGPLv3), 2. Documentation, Architecture & Schemas (CC BY-NC-SA 4.0), Licensing Terms

### Community 167 - "Types::QueryType"
Cohesion: 0.25
Nodes (3): BaseObject, Types, Types::QueryType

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
Cohesion: 0.07
Nodes (12): PanoramicController, PanoramicSloEvaluation, CanonicalTranscriptionStatusService, PanoramicBpmnExporter, PanoramicComparisonService, PanoramicComparisonService::IncompatibleRuns, StandardError, PanoramicFlowRegistry (+4 more)

### Community 174 - "VideoTitleCurationService"
Cohesion: 0.10
Nodes (6): enrich_asset!(), RetroactiveEnrichmentService, VideoMetadataExtractor, VideoTitleCurationService, VideoTitleCurationService::Result, VideoTitleGenerator

### Community 175 - "audit_report"
Cohesion: 0.67
Nodes (3): audit_report(), safe_anchored_path?(), validate!()

### Community 176 - "MediaAssetsController"
Cohesion: 0.05
Nodes (20): MediaAssetsController, ValidateSyncStateJob, MediaInterruptionRecoveryService, atomic_write(), generate_slug(), load_video_manifest!(), StandardError, register_in_video_assets() (+12 more)

### Community 178 - "operations_health_service.rb"
Cohesion: 0.07
Nodes (23): IntelligenceController, MediaAssetChunk, index_all_unindexed!(), index_asset!(), EmbeddingService, ask(), clean_output(), format_timestamp() (+15 more)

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
Cohesion: 0.06
Nodes (41): AhoyDashboardController, Ahoy::Event, Ahoy::Visit, ApplicationRecord, Base, MediaAssetEvent, MediaAssetVersion, PanoramicObservation (+33 more)

### Community 190 - "youtube_request_logger_service.rb"
Cohesion: 0.22
Nodes (12): append_entry(), each_line_reverse(), extract_params(), generate_optimization_insights(), has_close_calls?(), log_file(), log_request(), read_entries() (+4 more)

### Community 191 - "properties"
Cohesion: 0.05
Nodes (40): type, description, type, type, $id, type, properties, collector_online (+32 more)

### Community 199 - "ApplicationJob"
Cohesion: 0.12
Nodes (7): ApplicationJob, Base, EphemeralitySweepJob, IndexMediaAssetsJob, MaintenanceVacuumJob, PanoramicSloEvaluationJob, AssetVectorIndexService

### Community 200 - "ApplicationController"
Cohesion: 0.13
Nodes (5): ApiController, ApplicationController, Base, DashboardController, LiveStreamController

### Community 201 - "video_insert_calls_used"
Cohesion: 0.67
Nodes (3): video_insert_calls_used, minimum, type

### Community 202 - ".execute"
Cohesion: 0.10
Nodes (6): GraphqlController, MediaPipelineSchema, CreatePanoramicRunMeasurements, ActivateMediaPublicationV2, AddPanoramicWorkflowContext, Schema

### Community 204 - "Panoramic View Public Tracer"
Cohesion: 0.20
Nodes (10): Dashboard layout, Evidence limits, Panoramic View Public Tracer, Public playlist, Purpose, Quota and public disclosure, Run procedure, Separate control execution: November 2, 2026 (+2 more)

### Community 215 - "Mutations::UpdateMediaAsset"
Cohesion: 0.40
Nodes (3): Mutations, Mutations::UpdateMediaAsset, BaseMutation

### Community 229 - "Operator Cancellation and POSIX Signal Recovery Plan"
Cohesion: 0.13
Nodes (14): 1. Preserve source identity and clarify residency, 2. Add explicit, reversible operator cancellation, 3. Define POSIX signal handling and recovery, 4. Make Panoramic View represent dispositions accurately, 5. Apply cancellation to the confirmed throwaway recordings, Acceptance checks, Activation update, Backfill and recovery follow-up (+6 more)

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

### Community 260 - "Media Pipeline Operations & Runbooks"
Cohesion: 0.29
Nodes (6): 1. YouTube Quota Cooldown, 2. Retrying Failed Jobs, Database Backups, Failure Redress, Media Pipeline Operations & Runbooks, Panoramic View operations

### Community 266 - "Mutations::RetryAsset"
Cohesion: 0.40
Nodes (3): Mutations, Mutations::RetryAsset, BaseMutation

## Knowledge Gaps
- **320 isolated node(s):** `Companion Repositories & Their Roles`, `Cross-Tool Handoffs (Immediate Working Context)`, `System & Architecture Knowledge Graphs (`graphify`)`, `CareerOS Datalake & Historical Content (Transcripts & Dossiers)`, `Centralized Pipeline Configuration (`PipelineConfigService`)` (+315 more)
  These have ≤1 connection - possible missing edges or undocumented components. (Counts symbols only; 800 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)
- **46 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `MediaAsset` connect `MediaAsset` to `PipelineConfigService`, `MediaTarget`, `PipelineStatusService`, `find_asset`, `Mutations::RetryAsset`, `PipelineInventoryService`, `ScanIntakeQueuesJob`, `MediaRecoveryService`, `Types::QueryType`, `ephemerality_service.rb`, `VideoTitleCurationService`, `MediaAssetsController`, `operations_health_service.rb`, `.perform`, `GeolocationBackfillService`, `panoramic_trail_service.rb`, `ApplicationJob`, `ApplicationController`, `HydrateMediaAssetJob`, `Mutations::UpdateMediaAsset`, `MediaIdentityBackfillService`?**
  _High betweenness centrality (0.106) - this node is a cross-community bridge._
- **Why does `PipelineConfigService` connect `PipelineConfigService` to `MediaTarget`, `PipelineStatusService`, `ApplicationController`, `GoogleDriveClient`, `VideoTitleCurationService`, `MediaEnrichmentSteps`, `MediaAsset`, `MediaAssetsController`, `operations_health_service.rb`, `pipeline_config_service.rb`, `PipelineInventoryService`, `MediaStaging`, `ScanIntakeQueuesJob`, `youtube_request_logger_service.rb`?**
  _High betweenness centrality (0.071) - this node is a cross-community bridge._
- **Why does `ApplicationController` connect `ApplicationController` to `MediaTarget`, `.execute`, `PanoramicController`, `operations_health_service.rb`, `panoramic_trail_service.rb`, `ScanIntakeQueuesJob`?**
  _High betweenness centrality (0.031) - this node is a cross-community bridge._
- **What connects `Companion Repositories & Their Roles`, `Cross-Tool Handoffs (Immediate Working Context)`, `System & Architecture Knowledge Graphs (`graphify`)` to the rest of the system?**
  _320 weakly-connected nodes found - possible documentation gaps or missing edges._
- **Should `Panoramic View Tracer Harness` be split into smaller, more focused modules?**
  _Cohesion score 0.06060606060606061 - nodes in this community are weakly interconnected._
- **Should `PipelineConfigService` be split into smaller, more focused modules?**
  _Cohesion score 0.06060606060606061 - nodes in this community are weakly interconnected._
- **Should `Subcommands` be split into smaller, more focused modules?**
  _Cohesion score 0.1111111111111111 - nodes in this community are weakly interconnected._