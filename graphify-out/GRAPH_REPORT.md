# Graph Report - media-pipeline  (2026-10-30)

## Corpus Check
- 265 files · ~119,942 words
- Verdict: corpus is large enough that graph structure adds value.

## Summary
- 1295 nodes · 1680 edges · 219 communities (75 shown, 37 thin omitted)
- Extraction: 99% EXTRACTED · 1% INFERRED · 0% AMBIGUOUS · INFERRED: 16 edges (avg confidence: 0.85)
- Token cost: 0 input · 0 output

## Graph Freshness
- Built from commit: `ee580fd1`
- Run `git rev-parse HEAD` and compare to check if the graph is stale.
- Run `graphify update .` after code changes (no API cost).

## Community Hubs (Navigation)
- ApplicationRecord
- properties
- YoutubeClient
- Subcommands
- telemetry
- MediaTarget
- properties
- properties
- PipelineStatusService
- ApplicationController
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
- PipelineConfigService
- updated_at
- mp-verify
- post-commit
- pre-commit
- pre-push
- env_val
- enum
- .perform
- Media Pipeline Operations & Runbooks
- media_pipeline_coordinated_copy.swift
- required
- Media Publication Pipeline
- README.md
- post-checkout
- SoundAboveCurriculumService
- required
- PublishDispatchJob
- status.schema.json
- Media Pipeline Architecture & System Boundaries
- .payload
- null
- AGENTS.md: Media Pipeline Agent Profile & Architecture
- AddEvergreenToMediaAssets
- ephemerality_service.rb
- mp-status
- VideoTitleCurationService
- audit_report
- MediaAssetsController
- quota
- RTK.md
- cadence_analyzer_service.rb
- GeolocationBackfillService
- GEMINI.md: Gemini CLI & Antigravity Project Guidance
- youtube_request_logger_service.rb
- MediaRecoveryService
- intake_quarantine_service.rb
- Media Pipeline API Reference
- Licensing Terms
- AddYoutubeUploadSessionUrlToMediaAssets
- Mutations::UpdateMediaAsset
- DashboardController
- Media Pipeline Workflow Map
- items
- media/README.md

## God Nodes (most connected - your core abstractions)
1. `MediaAsset` - 84 edges
2. `PipelineConfigService` - 45 edges
3. `env_val()` - 35 edges
4. `YoutubeClient` - 27 edges
5. `MediaTarget` - 23 edges
6. `ScanIntakeQueuesJob` - 19 edges
7. `PipelineStatusService` - 18 edges
8. `SentimentInsightClassifierService` - 18 edges
9. `MediaAssetsController` - 17 edges
10. `YoutubeQuotaService` - 16 edges

## Surprising Connections (you probably didn't know these)
- `log_file()` --calls--> `PipelineConfigService`  [EXTRACTED]
  app/services/youtube_request_logger_service.rb → app/services/pipeline_config_service.rb
- `quota_metrics()` --references--> `YoutubeQuotaService`  [EXTRACTED]
  app/services/operations_health_service.rb → app/services/youtube_quota_service.rb
- `queue_metrics()` --references--> `PipelineConfigService`  [EXTRACTED]
  app/services/operations_health_service.rb → app/services/pipeline_config_service.rb
- `EnrichMediaAssetJob` --mixes_in--> `MediaStaging`  [EXTRACTED]
  app/jobs/enrich_media_asset_job.rb → app/jobs/concerns/media_staging.rb
- `HydrateMediaAssetJob` --mixes_in--> `MediaStaging`  [EXTRACTED]
  app/jobs/hydrate_media_asset_job.rb → app/jobs/concerns/media_staging.rb

## Import Cycles
- None detected.

## Communities (219 total, 37 thin omitted)

### Community 0 - "ApplicationRecord"
Cohesion: 0.06
Nodes (23): AhoyDashboardController, Ahoy::Event, Ahoy::Visit, ApplicationRecord, Base, MediaAssetChunk, MediaAssetVersion, index_all_unindexed!() (+15 more)

### Community 1 - "properties"
Cohesion: 0.15
Nodes (13): type, type, properties, host, port, queues, service, timestamp (+5 more)

### Community 2 - "YoutubeClient"
Cohesion: 0.11
Nodes (10): PublishMediaAssetJob, EphemeralityService, StandardError, YoutubeClient, YoutubeClient::QuotaExceededError, YoutubeClient::UploadSessionExpiredError, YoutubeQuotaService, YoutubeRequestLoggerService (+2 more)

### Community 3 - "Subcommands"
Cohesion: 0.18
Nodes (11): 10. `mp-verify`, 1. `mp-status`, 2. `mp-reconcile`, 3. `mp-recover`, 4. `mp-titles`, 5. `mp-scan`, 6. `mp-sync`, 7. `mp-backup` (+3 more)

### Community 4 - "telemetry"
Cohesion: 0.20
Nodes (10): type, type, collector_online, endpoint, telemetry, properties, required, type (+2 more)

### Community 5 - "MediaTarget"
Cohesion: 0.05
Nodes (17): OperationsController, Mutations, Mutations::SyncTargets, BaseMutation, MediaTarget, LegacyMigrationService, storage_conventions_report(), format_size() (+9 more)

### Community 6 - "properties"
Cohesion: 0.11
Nodes (19): minimum, type, type, type, properties, type, asset_count, elapsed_seconds (+11 more)

### Community 7 - "properties"
Cohesion: 0.07
Nodes (28): properties, required, type, maximum, minimum, type, enum, type (+20 more)

### Community 9 - "ApplicationController"
Cohesion: 0.07
Nodes (14): ApiController, ApplicationController, Base, GraphqlController, IntelligenceController, LiveStreamController, MediaPipelineSchema, ask() (+6 more)

### Community 10 - "properties"
Cohesion: 0.09
Nodes (22): minimum, type, minimum, type, minimum, type, minimum, type (+14 more)

### Community 11 - "2. Core Operational Tenets"
Cohesion: 0.12
Nodes (15): 1. Executive Summary & Purpose, 2. Core Operational Tenets, 3. System Context & Component Topology, 4. Key Publishing Tracks & Content Calibration, 5. Non-Negotiable Engineering Constraints, Media Pipeline System: Purpose Specification & Core Mission, Tenet 1: Zero Permanent Local Disk Footprint (Zero Disk Waste), Tenet 2: Strict Single-Worker Serial Concurrency (1-Item WIP Limit) (+7 more)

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
Cohesion: 0.25
Nodes (8): 1. GraphQL API (`/graphql`), Example Mutations, Example Queries, Interactive GraphiQL IDE, Media Targets with Nested Assets, Pipeline Telemetry & Queue Counts, Retry Failed or Blocked Asset, Trigger Ingress Queue Scan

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

### Community 70 - "PipelineConfigService"
Cohesion: 0.05
Nodes (26): Admin, Admin::OperationsController, Mutations, Mutations::TriggerScan, BaseMutation, MediaStaging, MediaStaging::StagingDeferred, StandardError (+18 more)

### Community 71 - "updated_at"
Cohesion: 0.67
Nodes (3): updated_at, format, type

### Community 75 - "post-commit"
Cohesion: 0.40
Nodes (4): post-commit script, GRAPHIFY_CHANGED, GRAPHIFY_REBUILD_LOG, PYTHONHASHSEED

### Community 150 - "env_val"
Cohesion: 0.06
Nodes (34): bind_host(), cloud_bases(), cloud_root_pattern(), cloud_root_patterns(), cooldown_state_file(), credentials_paths(), dehum_archive_dir(), dehum_root() (+26 more)

### Community 151 - "enum"
Cohesion: 0.33
Nodes (10): required, enum, blocked, failed, hydrating, pending, processed, processing (+2 more)

### Community 152 - ".perform"
Cohesion: 0.05
Nodes (19): Mutations, Mutations::RetryAsset, BaseMutation, ApplicationJob, Base, MediaEnrichmentSteps, MediaLaneFailure, EnrichMediaAssetJob (+11 more)

### Community 153 - "Media Pipeline Operations & Runbooks"
Cohesion: 0.20
Nodes (9): 1. YouTube Quota Cooldown, 2. Retrying Failed Jobs, Database Backups, Failure Redress, Health and Video Reconciliation, Launchd Daemon, Media Pipeline Operations & Runbooks, Nginx Vhost (+1 more)

### Community 154 - "media_pipeline_coordinated_copy.swift"
Cohesion: 0.25
Nodes (8): CopyFailure, fail(), CustomStringConvertible, Darwin, Error, Foundation, Never, String

### Community 155 - "required"
Cohesion: 0.20
Nodes (10): required, host, port, queues, quota, recent_events, service, targets (+2 more)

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

### Community 163 - "status.schema.json"
Cohesion: 0.33
Nodes (5): description, $id, $schema, title, type

### Community 164 - "Media Pipeline Architecture & System Boundaries"
Cohesion: 0.40
Nodes (4): 1. Clean System Boundaries, 2. Telemetry and Golden Signals, 3. Storage Hierarchy and Zero Disk Waste, Media Pipeline Architecture & System Boundaries

### Community 167 - ".payload"
Cohesion: 0.18
Nodes (3): BaseObject, Types, Types::QueryType

### Community 168 - "null"
Cohesion: 0.16
Nodes (17): type, type, error, in_cooldown, reason, resets_at, target, title (+9 more)

### Community 169 - "AGENTS.md: Media Pipeline Agent Profile & Architecture"
Cohesion: 0.09
Nodes (21): 1. Place in the Ecosystem, 2. Where to Find Information & Context, 3. How to Get Help & Diagnostics, 4. Required Invariants & Ground Truth, 5. Background Jobs & Two-Lane Decoupled Workflow, 6. Pre-Commit Verification Contract, AGENTS.md: Media Pipeline Agent Profile & Architecture, AI Agent stdio Protocol (MCP) (+13 more)

### Community 172 - "ephemerality_service.rb"
Cohesion: 0.73
Nodes (5): deduplicate_playlist_items!(), evergreen_asset?(), evergreen_video_ids_for(), extract_video_id(), reconcile!()

### Community 174 - "VideoTitleCurationService"
Cohesion: 0.10
Nodes (6): enrich_asset!(), RetroactiveEnrichmentService, VideoMetadataExtractor, VideoTitleCurationService, VideoTitleCurationService::Result, VideoTitleGenerator

### Community 175 - "audit_report"
Cohesion: 0.67
Nodes (3): audit_report(), safe_anchored_path?(), validate!()

### Community 176 - "MediaAssetsController"
Cohesion: 0.07
Nodes (13): MediaAssetsController, ValidateSyncStateJob, atomic_write(), generate_slug(), load_video_manifest!(), StandardError, register_in_video_assets(), save_transcript_dossier() (+5 more)

### Community 178 - "quota"
Cohesion: 0.50
Nodes (4): quota, required, type, in_cooldown

### Community 182 - "cadence_analyzer_service.rb"
Cohesion: 0.53
Nodes (5): analyze_asset(), CadenceAnalyzerService, cohort_summary(), compute_sentiment(), compute_themes()

### Community 185 - "GEMINI.md: Gemini CLI & Antigravity Project Guidance"
Cohesion: 0.22
Nodes (8): Ecosystem Context & Lateral Information Retrieval, GEMINI.md: Gemini CLI & Antigravity Project Guidance, How to Get Help & Diagnostics, How to Query Knowledge & Code Graphs, Non-Negotiable Canonical Entity Naming & Ground Truth, Required Project Context, The Ponytail Principle: Reducing Premature Technical Debt, Verification Gates & Quality Contracts

### Community 190 - "youtube_request_logger_service.rb"
Cohesion: 0.22
Nodes (12): append_entry(), each_line_reverse(), extract_params(), generate_optimization_insights(), has_close_calls?(), log_file(), log_request(), read_entries() (+4 more)

### Community 200 - "intake_quarantine_service.rb"
Cohesion: 0.43
Nodes (5): corrupt_reason(), notify!(), probe_ok?(), quarantine!(), record!()

### Community 202 - "Media Pipeline API Reference"
Cohesion: 0.50
Nodes (3): 2. REST & SSE Endpoints, 3. Schema Definitions, Media Pipeline API Reference

### Community 206 - "Licensing Terms"
Cohesion: 0.50
Nodes (3): 1. Software & Code (GNU AGPLv3), 2. Documentation, Architecture & Schemas (CC BY-NC-SA 4.0), Licensing Terms

### Community 215 - "Mutations::UpdateMediaAsset"
Cohesion: 0.40
Nodes (3): Mutations, Mutations::UpdateMediaAsset, BaseMutation

### Community 229 - "Media Pipeline Workflow Map"
Cohesion: 0.22
Nodes (8): Asset lifecycle and decision points, Failure paths and safety rules, Implementation map, Media Pipeline Workflow Map, Runtime sequence, Small fixture and safe checks, State and persistence notes, System boundary

### Community 230 - "items"
Cohesion: 0.20
Nodes (10): type, recent_events, stalled_assets, targets, items, type, items, type (+2 more)

## Knowledge Gaps
- **222 isolated node(s):** `Companion Repositories & Their Roles`, `Cross-Tool Handoffs (Immediate Working Context)`, `System & Architecture Knowledge Graphs (`graphify`)`, `CareerOS Datalake & Historical Content (Transcripts & Dossiers)`, `Centralized Pipeline Configuration (`PipelineConfigService`)` (+217 more)
  These have ≤1 connection - possible missing edges or undocumented components. (Counts symbols only; 622 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)
- **37 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `MediaAsset` connect `MediaAsset` to `ApplicationRecord`, `PublishDispatchJob`, `YoutubeClient`, `MediaTarget`, `PipelineConfigService`, `.payload`, `PipelineStatusService`, `MediaRecoveryService`, `ephemerality_service.rb`, `mp-status`, `VideoTitleCurationService`, `MediaAssetsController`, `PipelineInventoryService`, `Mutations::UpdateMediaAsset`, `.perform`, `GeolocationBackfillService`, `DashboardController`?**
  _High betweenness centrality (0.096) - this node is a cross-community bridge._
- **Why does `PipelineConfigService` connect `PipelineConfigService` to `ApplicationRecord`, `PublishDispatchJob`, `YoutubeClient`, `MediaTarget`, `.payload`, `PipelineStatusService`, `GoogleDriveClient`, `VideoTitleCurationService`, `pipeline_config_service.rb`, `PipelineInventoryService`, `.perform`, `youtube_request_logger_service.rb`?**
  _High betweenness centrality (0.083) - this node is a cross-community bridge._
- **Why does `MediaTarget` connect `MediaTarget` to `ApplicationRecord`, `YoutubeClient`, `PipelineConfigService`, `.payload`, `PipelineStatusService`, `MediaAssetsController`, `PipelineInventoryService`?**
  _High betweenness centrality (0.024) - this node is a cross-community bridge._
- **What connects `Companion Repositories & Their Roles`, `Cross-Tool Handoffs (Immediate Working Context)`, `System & Architecture Knowledge Graphs (`graphify`)` to the rest of the system?**
  _222 weakly-connected nodes found - possible documentation gaps or missing edges._
- **Should `ApplicationRecord` be split into smaller, more focused modules?**
  _Cohesion score 0.06025641025641026 - nodes in this community are weakly interconnected._
- **Should `YoutubeClient` be split into smaller, more focused modules?**
  _Cohesion score 0.11341463414634147 - nodes in this community are weakly interconnected._
- **Should `MediaTarget` be split into smaller, more focused modules?**
  _Cohesion score 0.05263157894736842 - nodes in this community are weakly interconnected._