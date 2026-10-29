# Graph Report - media-pipeline  (2026-10-29)

## Corpus Check
- 251 files · ~111,957 words
- Verdict: corpus is large enough that graph structure adds value.

## Summary
- 1273 nodes · 1628 edges · 226 communities (75 shown, 45 thin omitted)
- Extraction: 99% EXTRACTED · 1% INFERRED · 0% AMBIGUOUS · INFERRED: 17 edges (avg confidence: 0.85)
- Token cost: 0 input · 0 output

## Graph Freshness
- Built from commit: `955c9644`
- Run `git rev-parse HEAD` and compare to check if the graph is stale.
- Run `graphify update .` after code changes (no API cost).

## Community Hubs (Navigation)
- VideoMetadataExtractor
- properties
- YoutubeClient
- Subcommands
- transcript_chunker_service.rb
- MediaTarget
- properties
- enum
- .index
- MediaAssetsController
- properties
- 2. Core Operational Tenets
- GoogleDriveClient
- TranscriptEnrichmentService
- mp-svc
- 4. Key Logic Contracts & Edge Case Defenses
- MediaAsset
- 1. GraphQL API (`/graphql`)
- ScanIntakeQueuesJob
- Enrich / Publish Lane Partition Specification
- SolidQueueOtel
- PipelineInventoryService
- SentimentInsightClassifierService
- mp-devtools
- Media Pipeline Operator
- Types
- Panoramic View: Media Publication Pipeline Cartography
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
- BaseObject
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
- mp-verify
- post-commit
- pre-commit
- pre-push
- env_val
- PipelineConfigService
- EnrichMediaAssetJob
- Media Pipeline Operations & Runbooks
- media_intelligence_service.rb
- mp-service
- Media Publication Pipeline
- README.md
- post-checkout
- SoundAboveCurriculumService
- required
- .handle_tool_call
- MediaStaging
- Media Pipeline Architecture & System Boundaries
- Types::QueryType
- null
- AGENTS.md: Media Pipeline Agent Profile & Architecture
- AddEvergreenToMediaAssets
- Admin::OperationsController
- operations_health_service.rb
- .curate
- audit_report
- ephemerality_service.rb
- enrich_asset!
- BaseObject
- items
- cadence_analyzer_service.rb
- GeolocationBackfillService
- GEMINI.md: Gemini CLI & Antigravity Project Guidance
- .payload
- youtube_request_logger_service.rb
- .perform
- MediaRecoveryService
- intake_quarantine_service.rb
- Mutations::RetryAsset
- Media Pipeline API Reference
- .handle_tool_call
- MaintenanceVacuumJob
- properties
- Licensing Terms
- AddYoutubeUploadSessionUrlToMediaAssets
- .perform
- MediaLaneFailure
- ApplicationController
- Mutations::UpdateMediaAsset
- site_sync_service.rb
- DashboardController
- StandardError

## God Nodes (most connected - your core abstractions)
1. `MediaAsset` - 77 edges
2. `PipelineConfigService` - 45 edges
3. `env_val()` - 35 edges
4. `YoutubeClient` - 25 edges
5. `MediaTarget` - 24 edges
6. `ScanIntakeQueuesJob` - 19 edges
7. `SentimentInsightClassifierService` - 18 edges
8. `MediaAssetsController` - 17 edges
9. `PipelineStatusService` - 16 edges
10. `MediaStaging` - 15 edges

## Surprising Connections (you probably didn't know these)
- `queue_metrics()` --calls--> `PipelineConfigService`  [EXTRACTED]
  app/services/operations_health_service.rb → app/services/pipeline_config_service.rb
- `quota_metrics()` --calls--> `YoutubeQuotaService`  [EXTRACTED]
  app/services/operations_health_service.rb → app/services/youtube_quota_service.rb
- `log_file()` --calls--> `PipelineConfigService`  [EXTRACTED]
  app/services/youtube_request_logger_service.rb → app/services/pipeline_config_service.rb
- `EnrichMediaAssetJob` --mixes_in--> `MediaEnrichmentSteps`  [EXTRACTED]
  app/jobs/enrich_media_asset_job.rb → app/jobs/concerns/media_enrichment_steps.rb
- `PublishMediaAssetJob` --mixes_in--> `MediaEnrichmentSteps`  [EXTRACTED]
  app/jobs/publish_media_asset_job.rb → app/jobs/concerns/media_enrichment_steps.rb

## Import Cycles
- None detected.

## Communities (226 total, 45 thin omitted)

### Community 1 - "properties"
Cohesion: 0.04
Nodes (48): type, description, type, required, type, type, $id, type (+40 more)

### Community 2 - "YoutubeClient"
Cohesion: 0.20
Nodes (4): StandardError, YoutubeClient, YoutubeClient::QuotaExceededError, YoutubeRequestLoggerService

### Community 3 - "Subcommands"
Cohesion: 0.18
Nodes (11): 10. `mp-verify`, 1. `mp-status`, 2. `mp-reconcile`, 3. `mp-recover`, 4. `mp-titles`, 5. `mp-scan`, 6. `mp-sync`, 7. `mp-backup` (+3 more)

### Community 4 - "transcript_chunker_service.rb"
Cohesion: 0.09
Nodes (14): ApplicationJob, Base, IndexMediaAssetsJob, ValidateSyncStateJob, AssetVectorIndexService, index_all_unindexed!(), index_asset!(), SyncValidatorService (+6 more)

### Community 5 - "MediaTarget"
Cohesion: 0.05
Nodes (18): OperationsController, ApplicationController, Mutations, Mutations::SyncTargets, BaseMutation, MediaTarget, LegacyMigrationService, storage_conventions_report() (+10 more)

### Community 6 - "properties"
Cohesion: 0.10
Nodes (20): minimum, type, type, type, properties, type, asset_count, elapsed_seconds (+12 more)

### Community 7 - "enum"
Cohesion: 0.07
Nodes (34): properties, maximum, minimum, type, enum, type, http_status, pipeline_state (+26 more)

### Community 9 - "MediaAssetsController"
Cohesion: 0.12
Nodes (3): MediaAssetsController, ApplicationController, SiteSyncService

### Community 10 - "properties"
Cohesion: 0.09
Nodes (22): minimum, type, minimum, type, minimum, type, minimum, type (+14 more)

### Community 11 - "2. Core Operational Tenets"
Cohesion: 0.12
Nodes (15): 1. Executive Summary & Purpose, 2. Core Operational Tenets, 3. System Context & Component Topology, 4. Key Publishing Tracks & Content Calibration, 5. Non-Negotiable Engineering Constraints, Media Pipeline System: Purpose Specification & Core Mission, Tenet 1: Zero Permanent Local Disk Footprint (Zero Disk Waste), Tenet 2: Strict Single-Worker Serial Concurrency (1-Item WIP Limit) (+7 more)

### Community 14 - "mp-svc"
Cohesion: 0.45
Nodes (11): mp-svc script, check_status(), get_uid(), install_service(), restart_service(), run_doctor(), show_help(), show_logs() (+3 more)

### Community 15 - "4. Key Logic Contracts & Edge Case Defenses"
Cohesion: 0.15
Nodes (12): 1. Architectural Blueprint & Scripts Overview, 1. In-Flight Upload Stability Guard, 2. Directory & Queue Topology (Maildir Discipline), 2. Upstream YouTube Quota Management and Cooldown, 3. Self-Healing Process Liveness and Stranded File Recovery, 3. Substate Lifecycle & State Machine, 4. Key Logic Contracts & Edge Case Defenses, 4. Zero Permanent Local Footprint Eviction (+4 more)

### Community 17 - "1. GraphQL API (`/graphql`)"
Cohesion: 0.25
Nodes (8): 1. GraphQL API (`/graphql`), Example Mutations, Example Queries, Interactive GraphiQL IDE, Media Targets with Nested Assets, Pipeline Telemetry & Queue Counts, Retry Failed or Blocked Asset, Trigger Ingress Queue Scan

### Community 19 - "ScanIntakeQueuesJob"
Cohesion: 0.17
Nodes (4): ApplicationJob, ScanIntakeQueuesJob, CloudStagingService, IntakeQuarantineService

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

### Community 27 - "Panoramic View: Media Publication Pipeline Cartography"
Cohesion: 0.33
Nodes (5): 1. Spatial Topology, 2. Temporal Lifecycle, 3. Telemetry and Evidence, 4. Failure and Recovery Invariants, Panoramic View: Media Publication Pipeline Cartography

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
Cohesion: 0.29
Nodes (5): Types, Types::MediaAssetType, Types, Types::QueueMetricsType, BaseObject

### Community 45 - "Types"
Cohesion: 0.50
Nodes (3): BaseObject, Types, Types::MutationType

### Community 46 - "Types"
Cohesion: 0.50
Nodes (3): BaseObject, Types, Types::PipelineStatusType

### Community 49 - "MediaPipeline"
Cohesion: 0.50
Nodes (3): Application, MediaPipeline, MediaPipeline::Application

### Community 50 - "pull_request_template.md"
Cohesion: 0.50
Nodes (3): Description, Panoramic View Impact, Quality and Verification Checklist

### Community 75 - "post-commit"
Cohesion: 0.40
Nodes (4): post-commit script, GRAPHIFY_CHANGED, GRAPHIFY_REBUILD_LOG, PYTHONHASHSEED

### Community 150 - "env_val"
Cohesion: 0.06
Nodes (34): bind_host(), cloud_bases(), cloud_root_pattern(), cloud_root_patterns(), cooldown_state_file(), credentials_paths(), dehum_archive_dir(), dehum_root() (+26 more)

### Community 151 - "PipelineConfigService"
Cohesion: 0.20
Nodes (13): PipelineConfigService, can_afford?(), clear_cooldown!(), daily_budget(), in_cooldown?(), ledger_file(), next_reset_time(), notify_cooldown!() (+5 more)

### Community 152 - "EnrichMediaAssetJob"
Cohesion: 0.20
Nodes (6): EnrichMediaAssetJob, ApplicationJob, ProcessMediaAssetJob, ProcessMediaAssetJob::StagingDeferred, ApplicationJob, StagingDeferred

### Community 153 - "Media Pipeline Operations & Runbooks"
Cohesion: 0.20
Nodes (9): 1. YouTube Quota Cooldown, 2. Retrying Failed Jobs, Database Backups, Failure Redress, Health and Video Reconciliation, Launchd Daemon, Media Pipeline Operations & Runbooks, Nginx Vhost (+1 more)

### Community 154 - "media_intelligence_service.rb"
Cohesion: 0.15
Nodes (10): IntelligenceController, ApplicationController, EmbeddingService, ask(), clean_output(), format_timestamp(), MediaIntelligenceService, summarize_asset() (+2 more)

### Community 155 - "mp-service"
Cohesion: 0.47
Nodes (11): mp-service script, check_status(), get_uid(), install_service(), restart_service(), run_doctor(), show_help(), show_logs() (+3 more)

### Community 156 - "Media Publication Pipeline"
Cohesion: 0.22
Nodes (9): Architectural Topology, Documentation, Git Hooks, Key Capabilities, Media Publication Pipeline, Quality Gates, Linters, and Git Hooks, Running Quality Gates, Target Playlists (+1 more)

### Community 157 - "README.md"
Cohesion: 0.29
Nodes (4): Dispatcher: `mp`, Media Pipeline CLI Reference (`mp-*`), Media Pipeline Entity-Relationship Diagram, State Machine Lifecycle

### Community 158 - "post-checkout"
Cohesion: 0.50
Nodes (3): post-checkout script, GRAPHIFY_REBUILD_LOG, PYTHONHASHSEED

### Community 161 - "required"
Cohesion: 0.18
Nodes (11): required, asset_count, elapsed_seconds, filename, id, playlist_id, series_name, slug (+3 more)

### Community 163 - "MediaStaging"
Cohesion: 0.18
Nodes (5): MediaStaging, MediaStaging::StagingDeferred, StandardError, HydrateMediaAssetJob, ApplicationJob

### Community 164 - "Media Pipeline Architecture & System Boundaries"
Cohesion: 0.40
Nodes (4): 1. Clean System Boundaries, 2. Telemetry and Golden Signals, 3. Storage Hierarchy and Zero Disk Waste, Media Pipeline Architecture & System Boundaries

### Community 167 - "Types::QueryType"
Cohesion: 0.25
Nodes (3): BaseObject, Types, Types::QueryType

### Community 168 - "null"
Cohesion: 0.22
Nodes (13): type, error, resets_at, target, title, video_id, type, type (+5 more)

### Community 169 - "AGENTS.md: Media Pipeline Agent Profile & Architecture"
Cohesion: 0.09
Nodes (21): 1. Place in the Ecosystem, 2. Where to Find Information & Context, 3. How to Get Help & Diagnostics, 4. Required Invariants & Ground Truth, 5. Background Jobs & Two-Lane Decoupled Workflow, 6. Pre-Commit Verification Contract, AGENTS.md: Media Pipeline Agent Profile & Architecture, AI Agent stdio Protocol (MCP) (+13 more)

### Community 172 - "Admin::OperationsController"
Cohesion: 0.17
Nodes (5): Admin, Admin::OperationsController, ApplicationController, EphemeralitySweepJob, ApplicationJob

### Community 173 - "operations_health_service.rb"
Cohesion: 0.05
Nodes (20): AhoyDashboardController, ApplicationController, Base, GraphqlController, LiveStreamController, MediaPipelineSchema, Ahoy::Event, Ahoy::Visit (+12 more)

### Community 175 - "audit_report"
Cohesion: 0.67
Nodes (3): audit_report(), safe_anchored_path?(), validate!()

### Community 176 - "ephemerality_service.rb"
Cohesion: 0.73
Nodes (5): deduplicate_playlist_items!(), evergreen_asset?(), evergreen_video_ids_for(), extract_video_id(), reconcile!()

### Community 178 - "enrich_asset!"
Cohesion: 0.31
Nodes (3): enrich_asset!(), RetroactiveEnrichmentService, VideoTitleGenerator

### Community 181 - "items"
Cohesion: 0.20
Nodes (10): type, recent_events, stalled_assets, targets, items, type, items, type (+2 more)

### Community 182 - "cadence_analyzer_service.rb"
Cohesion: 0.53
Nodes (5): analyze_asset(), CadenceAnalyzerService, cohort_summary(), compute_sentiment(), compute_themes()

### Community 185 - "GEMINI.md: Gemini CLI & Antigravity Project Guidance"
Cohesion: 0.22
Nodes (8): Ecosystem Context & Lateral Information Retrieval, GEMINI.md: Gemini CLI & Antigravity Project Guidance, How to Get Help & Diagnostics, How to Query Knowledge & Code Graphs, Non-Negotiable Canonical Entity Naming & Ground Truth, Required Project Context, The Ponytail Principle: Reducing Premature Technical Debt, Verification Gates & Quality Contracts

### Community 190 - "youtube_request_logger_service.rb"
Cohesion: 0.22
Nodes (10): append_entry(), extract_params(), generate_optimization_insights(), has_close_calls?(), log_file(), log_request(), record_telemetry(), sanitize_headers() (+2 more)

### Community 200 - "intake_quarantine_service.rb"
Cohesion: 0.20
Nodes (8): Mutations, Mutations::TriggerScan, BaseMutation, corrupt_reason(), notify!(), probe_ok?(), quarantine!(), record!()

### Community 201 - "Mutations::RetryAsset"
Cohesion: 0.40
Nodes (3): Mutations, Mutations::RetryAsset, BaseMutation

### Community 202 - "Media Pipeline API Reference"
Cohesion: 0.50
Nodes (3): 2. REST & SSE Endpoints, 3. Schema Definitions, Media Pipeline API Reference

### Community 205 - "properties"
Cohesion: 0.50
Nodes (4): type, in_cooldown, reason, properties

### Community 206 - "Licensing Terms"
Cohesion: 0.50
Nodes (3): 1. Software & Code (GNU AGPLv3), 2. Documentation, Architecture & Schemas (CC BY-NC-SA 4.0), Licensing Terms

### Community 212 - ".perform"
Cohesion: 0.18
Nodes (6): PublishDispatchJob, ApplicationJob, PublishMediaAssetJob, ApplicationJob, EphemeralityService, YoutubeQuotaService

### Community 213 - "MediaLaneFailure"
Cohesion: 0.28
Nodes (4): MediaLaneFailure, classify_archetype(), normalize_distribution(), PipelineClassifierService

### Community 215 - "Mutations::UpdateMediaAsset"
Cohesion: 0.40
Nodes (3): Mutations, Mutations::UpdateMediaAsset, BaseMutation

### Community 216 - "site_sync_service.rb"
Cohesion: 0.70
Nodes (4): generate_slug(), register_in_video_assets(), save_transcript_dossier(), sync_asset!()

## Knowledge Gaps
- **211 isolated node(s):** `RetroactiveEnrichmentService`, `Dispatcher: `mp``, `1. `mp-status``, `2. `mp-reconcile``, `3. `mp-recover`` (+206 more)
  These have ≤1 connection - possible missing edges or undocumented components. (Counts symbols only; 615 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)
- **45 thin communities (<3 nodes) omitted from report** : run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `MediaAsset` connect `MediaAsset` to `YoutubeClient`, `transcript_chunker_service.rb`, `MediaTarget`, `.index`, `MediaAssetsController`, `ScanIntakeQueuesJob`, `PipelineInventoryService`, `PipelineConfigService`, `EnrichMediaAssetJob`, `MediaStaging`, `Types::QueryType`, `operations_health_service.rb`, `.curate`, `ephemerality_service.rb`, `GeolocationBackfillService`, `.payload`, `.perform`, `MediaRecoveryService`, `Mutations::RetryAsset`, `.handle_tool_call`, `.perform`, `Mutations::UpdateMediaAsset`, `DashboardController`?**
  _High betweenness centrality (0.083) - this node is a cross-community bridge._
- **Why does `PipelineConfigService` connect `PipelineConfigService` to `.perform`, `YoutubeClient`, `MediaStaging`, `MediaTarget`, `.index`, `.handle_tool_call`, `Admin::OperationsController`, `GoogleDriveClient`, `operations_health_service.rb`, `.curate`, `pipeline_config_service.rb`, `ScanIntakeQueuesJob`, `.perform`, `enrich_asset!`, `PipelineInventoryService`, `.payload`, `youtube_request_logger_service.rb`?**
  _High betweenness centrality (0.083) - this node is a cross-community bridge._
- **Why does `MediaTarget` connect `MediaTarget` to `Types::QueryType`, `MediaAssetsController`, `.handle_tool_call`, `operations_health_service.rb`, `ScanIntakeQueuesJob`, `.perform`, `PipelineInventoryService`?**
  _High betweenness centrality (0.023) - this node is a cross-community bridge._
- **What connects `RetroactiveEnrichmentService`, `Dispatcher: `mp``, `1. `mp-status`` to the rest of the system?**
  _211 weakly-connected nodes found - possible documentation gaps or missing edges._
- **Should `properties` be split into smaller, more focused modules?**
  _Cohesion score 0.04081632653061224 - nodes in this community are weakly interconnected._
- **Should `transcript_chunker_service.rb` be split into smaller, more focused modules?**
  _Cohesion score 0.09401709401709402 - nodes in this community are weakly interconnected._
- **Should `MediaTarget` be split into smaller, more focused modules?**
  _Cohesion score 0.05451127819548872 - nodes in this community are weakly interconnected._