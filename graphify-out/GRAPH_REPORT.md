# Graph Report - media-pipeline  (2026-10-27)

## Corpus Check
- 225 files · ~89,069 words
- Verdict: corpus is large enough that graph structure adds value.

## Summary
- 1043 nodes · 1280 edges · 191 communities (63 shown, 37 thin omitted)
- Extraction: 99% EXTRACTED · 1% INFERRED · 0% AMBIGUOUS · INFERRED: 12 edges (avg confidence: 0.85)
- Token cost: 0 input · 0 output

## Graph Freshness
- Built from commit: `70af64c9`
- Run `git rev-parse HEAD` and compare to check if the graph is stale.
- Run `graphify update .` after code changes (no API cost).

## Community Hubs (Navigation)
- .perform
- properties
- PipelineConfigService
- Subcommands
- transcript_chunker_service.rb
- MediaTarget
- properties
- MediaPipelineSchema
- .sync
- MediaAssetsController
- enum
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
- .handle_tool_call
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
- required
- operations_health_service.rb
- Media Pipeline Operations & Runbooks
- intake_quarantine_service.rb
- mp-service
- Media Publication Pipeline
- README.md
- post-checkout
- SoundAboveCurriculumService
- status.schema.json
- .handle_tool_call
- Admin::OperationsController
- Media Pipeline Architecture & System Boundaries
- OperationsController
- telemetry
- items
- AddEvergreenToMediaAssets
- required
- AddMediaAssetsCountToMediaTargets
- ephemerality_service.rb
- audit_report
- Mutations::TriggerScan
- ApplicationController
- BaseObject
- cadence_analyzer_service.rb
- MaintenanceVacuumJob
- StandardError

## God Nodes (most connected - your core abstractions)
1. `MediaAsset` - 60 edges
2. `PipelineConfigService` - 35 edges
3. `env_val()` - 34 edges
4. `YoutubeClient` - 19 edges
5. `MediaTarget` - 19 edges
6. `ScanIntakeQueuesJob` - 17 edges
7. `MediaAssetsController` - 17 edges
8. `PipelineStatusService` - 14 edges
9. `YoutubeQuotaService` - 14 edges
10. `GoogleDriveClient` - 12 edges

## Surprising Connections (you probably didn't know these)
- `quota_metrics()` --calls--> `YoutubeQuotaService`  [EXTRACTED]
  app/services/operations_health_service.rb → app/services/youtube_quota_service.rb
- `daemon_statuses()` --calls--> `PipelineConfigService`  [EXTRACTED]
  app/services/operations_health_service.rb → app/services/pipeline_config_service.rb
- `enrich_asset!()` --calls--> `PipelineConfigService`  [EXTRACTED]
  app/services/retroactive_enrichment_service.rb → app/services/pipeline_config_service.rb
- `daily_budget()` --calls--> `PipelineConfigService`  [EXTRACTED]
  app/services/youtube_quota_service.rb → app/services/pipeline_config_service.rb
- `ledger_file()` --calls--> `PipelineConfigService`  [EXTRACTED]
  app/services/youtube_quota_service.rb → app/services/pipeline_config_service.rb

## Import Cycles
- None detected.

## Communities (191 total, 37 thin omitted)

### Community 0 - ".perform"
Cohesion: 0.06
Nodes (18): Mutations, Mutations::RetryAsset, BaseMutation, MediaEnrichmentSteps, MediaLaneFailure, EnrichMediaAssetJob, ApplicationJob, ProcessMediaAssetJob (+10 more)

### Community 1 - "properties"
Cohesion: 0.18
Nodes (11): type, type, properties, host, port, service, timestamp, const (+3 more)

### Community 2 - "PipelineConfigService"
Cohesion: 0.08
Nodes (23): MediaStaging, MediaStaging::StagingDeferred, StandardError, PublishMediaAssetJob, ApplicationJob, EphemeralityService, PipelineConfigService, StandardError (+15 more)

### Community 3 - "Subcommands"
Cohesion: 0.18
Nodes (10): 1. `mp-status`, 2. `mp-scan`, 3. `mp-sync`, 4. `mp-backup`, 5. `mp-mcp`, 6. `mp-swiftbar`, 7. `mp-verify`, Dispatcher: `mp` (+2 more)

### Community 4 - "transcript_chunker_service.rb"
Cohesion: 0.07
Nodes (23): IntelligenceController, ApplicationController, ApplicationJob, Base, IndexMediaAssetsJob, ValidateSyncStateJob, AssetVectorIndexService, index_all_unindexed!() (+15 more)

### Community 5 - "MediaTarget"
Cohesion: 0.29
Nodes (3): MediaTarget, LegacyMigrationService, storage_conventions_report()

### Community 6 - "properties"
Cohesion: 0.06
Nodes (40): minimum, type, type, type, type, type, properties, type (+32 more)

### Community 7 - "MediaPipelineSchema"
Cohesion: 0.10
Nodes (7): ApiController, ApplicationController, Base, GraphqlController, LiveStreamController, MediaPipelineSchema, Schema

### Community 8 - ".sync"
Cohesion: 0.20
Nodes (4): Mutations, Mutations::SyncTargets, BaseMutation, TargetSyncService

### Community 9 - "MediaAssetsController"
Cohesion: 0.09
Nodes (7): MediaAssetsController, generate_slug(), register_in_video_assets(), save_transcript_dossier(), SiteSyncService, sync_asset!(), SyncValidatorService

### Community 10 - "enum"
Cohesion: 0.09
Nodes (27): minimum, type, minimum, type, minimum, type, minimum, type (+19 more)

### Community 11 - "2. Core Operational Tenets"
Cohesion: 0.12
Nodes (15): 1. Executive Summary & Purpose, 2. Core Operational Tenets, 3. System Context & Component Topology, 4. Key Publishing Tracks & Content Calibration, 5. Non-Negotiable Engineering Constraints, Media Pipeline System: Purpose Specification & Core Mission, Tenet 1: Zero Permanent Local Disk Footprint (Zero Disk Waste), Tenet 2: Strict Single-Worker Serial Concurrency (1-Item WIP Limit) (+7 more)

### Community 14 - "mp-svc"
Cohesion: 0.45
Nodes (11): mp-svc script, check_status(), get_uid(), install_service(), restart_service(), run_doctor(), show_help(), show_logs() (+3 more)

### Community 15 - "4. Key Logic Contracts & Edge Case Defenses"
Cohesion: 0.15
Nodes (12): 1. Architectural Blueprint & Scripts Overview, 1. In-Flight Upload Stability Guard, 2. Directory & Queue Topology (Maildir Discipline), 2. Upstream YouTube Quota Management and Cooldown, 3. Self-Healing Process Liveness and Stranded File Recovery, 3. Substate Lifecycle & State Machine, 4. Key Logic Contracts & Edge Case Defenses, 4. Zero Permanent Local Footprint Eviction (+4 more)

### Community 16 - "MediaAsset"
Cohesion: 0.06
Nodes (12): DashboardController, Mutations, Mutations::UpdateMediaAsset, BaseMutation, BaseObject, Types, Types::QueryType, MediaAsset (+4 more)

### Community 17 - "1. GraphQL API (`/graphql`)"
Cohesion: 0.17
Nodes (11): 1. GraphQL API (`/graphql`), 2. REST & SSE Endpoints, 3. Schema Definitions, Example Mutations, Example Queries, Interactive GraphiQL IDE, Media Pipeline API Reference, Media Targets with Nested Assets (+3 more)

### Community 19 - "ScanIntakeQueuesJob"
Cohesion: 0.18
Nodes (4): ApplicationJob, ScanIntakeQueuesJob, CloudStagingService, IntakeQuarantineService

### Community 20 - "Enrich / Publish Lane Partition Specification"
Cohesion: 0.15
Nodes (12): 1. Problem, 2. Decision, 3. Seams and compatibility, 4. Configuration (NIST SP 800-53 CM-6), 5. Surfaces, 6. Live state backfill, 7. Acceptance, Enrich / Publish Lane Partition Specification (+4 more)

### Community 22 - "PipelineInventoryService"
Cohesion: 0.27
Nodes (3): PipelineInventoryService, PipelineInventoryService::InventoryItem, PipelineInventoryService::SourceAuditItem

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
Nodes (33): bind_host(), cloud_bases(), cloud_root_pattern(), cloud_root_patterns(), cooldown_state_file(), credentials_paths(), dehum_archive_dir(), dehum_root() (+25 more)

### Community 151 - "required"
Cohesion: 0.20
Nodes (10): required, host, port, queues, quota, recent_events, service, targets (+2 more)

### Community 152 - "operations_health_service.rb"
Cohesion: 0.09
Nodes (13): AhoyDashboardController, Ahoy::Event, Ahoy::Visit, ApplicationRecord, Base, MediaAssetChunk, MediaAssetEvent, MediaAssetVersion (+5 more)

### Community 153 - "Media Pipeline Operations & Runbooks"
Cohesion: 0.22
Nodes (8): 1. YouTube Quota Cooldown, 2. Retrying Failed Jobs, Database Backups, Failure Redress, Launchd Daemon, Media Pipeline Operations & Runbooks, Nginx Vhost, Service Administration

### Community 154 - "intake_quarantine_service.rb"
Cohesion: 0.43
Nodes (5): corrupt_reason(), notify!(), probe_ok?(), quarantine!(), record!()

### Community 155 - "mp-service"
Cohesion: 0.45
Nodes (11): mp-service script, check_status(), get_uid(), install_service(), restart_service(), run_doctor(), show_help(), show_logs() (+3 more)

### Community 156 - "Media Publication Pipeline"
Cohesion: 0.22
Nodes (9): Architectural Topology, Documentation, Git Hooks, Key Capabilities, Media Publication Pipeline, Quality Gates, Linters, and Git Hooks, Running Quality Gates, Target Playlists (+1 more)

### Community 157 - "README.md"
Cohesion: 0.25
Nodes (5): Media Pipeline Entity-Relationship Diagram, State Machine Lifecycle, 1. Software & Code (GNU AGPLv3), 2. Documentation, Architecture & Schemas (CC BY-NC-SA 4.0), Licensing Terms

### Community 158 - "post-checkout"
Cohesion: 0.50
Nodes (3): post-checkout script, GRAPHIFY_REBUILD_LOG, PYTHONHASHSEED

### Community 161 - "status.schema.json"
Cohesion: 0.33
Nodes (5): description, $id, $schema, title, type

### Community 163 - "Admin::OperationsController"
Cohesion: 0.12
Nodes (7): Admin, Admin::OperationsController, ApplicationController, EphemeralitySweepJob, ApplicationJob, PublishDispatchJob, ApplicationJob

### Community 164 - "Media Pipeline Architecture & System Boundaries"
Cohesion: 0.40
Nodes (4): 1. Clean System Boundaries, 2. Telemetry and Golden Signals, 3. Storage Hierarchy and Zero Disk Waste, Media Pipeline Architecture & System Boundaries

### Community 168 - "telemetry"
Cohesion: 0.20
Nodes (10): type, type, collector_online, endpoint, telemetry, properties, required, type (+2 more)

### Community 169 - "items"
Cohesion: 0.29
Nodes (7): type, recent_events, targets, items, type, items, type

### Community 172 - "required"
Cohesion: 0.20
Nodes (10): required, asset_count, filename, id, playlist_id, series_name, slug, status (+2 more)

### Community 174 - "ephemerality_service.rb"
Cohesion: 0.73
Nodes (5): deduplicate_playlist_items!(), evergreen_asset?(), evergreen_video_ids_for(), extract_video_id(), reconcile!()

### Community 175 - "audit_report"
Cohesion: 0.67
Nodes (3): audit_report(), safe_anchored_path?(), validate!()

### Community 176 - "Mutations::TriggerScan"
Cohesion: 0.40
Nodes (3): Mutations, Mutations::TriggerScan, BaseMutation

### Community 182 - "cadence_analyzer_service.rb"
Cohesion: 0.53
Nodes (5): analyze_asset(), CadenceAnalyzerService, cohort_summary(), compute_sentiment(), compute_themes()

## Knowledge Gaps
- **150 isolated node(s):** `RetroactiveEnrichmentService`, `CadenceAnalyzerService`, `ApplicationHelper`, `type`, `type` (+145 more)
  These have ≤1 connection - possible missing edges or undocumented components. (Counts symbols only; 508 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)
- **37 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `PipelineConfigService` connect `PipelineConfigService` to `.perform`, `Admin::OperationsController`, `OperationsController`, `GoogleDriveClient`, `MediaAsset`, `pipeline_config_service.rb`, `ScanIntakeQueuesJob`, `PipelineInventoryService`, `.handle_tool_call`, `operations_health_service.rb`?**
  _High betweenness centrality (0.097) - this node is a cross-community bridge._
- **Why does `MediaAsset` connect `MediaAsset` to `.perform`, `PipelineConfigService`, `Admin::OperationsController`, `transcript_chunker_service.rb`, `MediaTarget`, `OperationsController`, `MediaAssetsController`, `ephemerality_service.rb`, `ScanIntakeQueuesJob`, `PipelineInventoryService`, `.handle_tool_call`, `operations_health_service.rb`?**
  _High betweenness centrality (0.086) - this node is a cross-community bridge._
- **Why does `MediaTarget` connect `MediaTarget` to `PipelineConfigService`, `.sync`, `MediaAssetsController`, `AddMediaAssetsCountToMediaTargets`, `MediaAsset`, `ScanIntakeQueuesJob`, `PipelineInventoryService`, `.handle_tool_call`, `operations_health_service.rb`?**
  _High betweenness centrality (0.043) - this node is a cross-community bridge._
- **What connects `RetroactiveEnrichmentService`, `CadenceAnalyzerService`, `ApplicationHelper` to the rest of the system?**
  _150 weakly-connected nodes found - possible documentation gaps or missing edges._
- **Should `.perform` be split into smaller, more focused modules?**
  _Cohesion score 0.05920444033302498 - nodes in this community are weakly interconnected._
- **Should `PipelineConfigService` be split into smaller, more focused modules?**
  _Cohesion score 0.08220211161387632 - nodes in this community are weakly interconnected._
- **Should `transcript_chunker_service.rb` be split into smaller, more focused modules?**
  _Cohesion score 0.06827880512091039 - nodes in this community are weakly interconnected._