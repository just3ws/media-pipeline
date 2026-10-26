# Graph Report - media-pipeline  (2026-10-26)

## Corpus Check
- 205 files · ~80,218 words
- Verdict: corpus is large enough that graph structure adds value.

## Summary
- 935 nodes · 1105 edges · 181 communities (64 shown, 35 thin omitted)
- Extraction: 100% EXTRACTED · 0% INFERRED · 0% AMBIGUOUS
- Token cost: 0 input · 0 output

## Graph Freshness
- Built from commit: `5ad35ca5`
- Run `git rev-parse HEAD` and compare to check if the graph is stale.
- Run `graphify update .` after code changes (no API cost).

## Community Hubs (Navigation)
- PipelineConfigService
- properties
- YoutubeClient
- Subcommands
- transcript_chunker_service.rb
- ScanIntakeQueuesJob
- properties
- operations_health_service.rb
- MediaTarget
- MediaAssetsController
- properties
- 2. Core Operational Tenets
- GoogleDriveClient
- TranscriptEnrichmentService
- mp-svc
- 4. Key Logic Contracts & Edge Case Defenses
- MediaAsset
- 1. GraphQL API (`/graphql`)
- media_intelligence_service.rb
- telemetry
- SolidQueueOtel
- MediaPipelineSchema
- Mutations::SyncTargets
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
- mp-verify
- post-commit
- pre-commit
- pre-push
- env_val
- required
- Mutations::TriggerScan
- Media Pipeline Operations & Runbooks
- intake_quarantine_service.rb
- mp-service
- Media Publication Pipeline
- README.md
- post-checkout
- SoundAboveCurriculumService
- enum
- .handle_tool_call
- ephemerality_service.rb
- Media Pipeline Architecture & System Boundaries
- quota
- youtube_quota_service.rb
- GeolocationBackfillService
- AddEvergreenToMediaAssets
- AddMediaAssetsCountToMediaTargets
- status.schema.json
- .handle_tool_call
- audit_report
- blocked
- pending
- ApplicationController
- BaseObject
- ApplicationJob

## God Nodes (most connected - your core abstractions)
1. `MediaAsset` - 52 edges
2. `env_val()` - 32 edges
3. `YoutubeClient` - 18 edges
4. `MediaAssetsController` - 17 edges
5. `ProcessMediaAssetJob` - 17 edges
6. `PipelineConfigService` - 17 edges
7. `ScanIntakeQueuesJob` - 17 edges
8. `MediaTarget` - 15 edges
9. `GoogleDriveClient` - 12 edges
10. `TranscriptEnrichmentService` - 12 edges

## Surprising Connections (you probably didn't know these)
- `next_reset_time()` --calls--> `PipelineConfigService`  [EXTRACTED]
  app/services/youtube_quota_service.rb → app/services/pipeline_config_service.rb
- `index_all_unindexed!()` --calls--> `MediaAsset`  [EXTRACTED]
  app/services/asset_vector_index_service.rb → app/models/media_asset.rb
- `reconcile!()` --calls--> `MediaAsset`  [EXTRACTED]
  app/services/ephemerality_service.rb → app/models/media_asset.rb
- `throughput_metrics()` --calls--> `MediaAsset`  [EXTRACTED]
  app/services/operations_health_service.rb → app/models/media_asset.rb
- `unblock_expired_assets!()` --calls--> `MediaAsset`  [EXTRACTED]
  app/services/youtube_quota_service.rb → app/models/media_asset.rb

## Import Cycles
- None detected.

## Communities (181 total, 35 thin omitted)

### Community 0 - "PipelineConfigService"
Cohesion: 0.14
Nodes (5): Admin, Admin::OperationsController, CloudStagingService, PipelineConfigService, ApplicationController

### Community 1 - "properties"
Cohesion: 0.15
Nodes (13): type, type, properties, host, port, service, targets, timestamp (+5 more)

### Community 2 - "YoutubeClient"
Cohesion: 0.07
Nodes (14): Mutations, Mutations::RetryAsset, BaseMutation, MaintenanceVacuumJob, ProcessMediaAssetJob, quota_metrics(), enrich_asset!(), RetroactiveEnrichmentService (+6 more)

### Community 3 - "Subcommands"
Cohesion: 0.18
Nodes (10): 1. `mp-status`, 2. `mp-scan`, 3. `mp-sync`, 4. `mp-backup`, 5. `mp-mcp`, 6. `mp-swiftbar`, 7. `mp-verify`, Dispatcher: `mp` (+2 more)

### Community 4 - "transcript_chunker_service.rb"
Cohesion: 0.10
Nodes (14): ApplicationJob, Base, IndexMediaAssetsJob, ValidateSyncStateJob, AssetVectorIndexService, index_all_unindexed!(), index_asset!(), EmbeddingService (+6 more)

### Community 5 - "ScanIntakeQueuesJob"
Cohesion: 0.26
Nodes (3): ApplicationJob, ScanIntakeQueuesJob, IntakeQuarantineService

### Community 6 - "properties"
Cohesion: 0.05
Nodes (49): minimum, type, type, type, type, type, properties, required (+41 more)

### Community 7 - "operations_health_service.rb"
Cohesion: 0.08
Nodes (13): AhoyDashboardController, Ahoy::Event, Ahoy::Visit, ApplicationRecord, Base, MediaAssetChunk, MediaAssetEvent, MediaAssetVersion (+5 more)

### Community 8 - "MediaTarget"
Cohesion: 0.21
Nodes (3): MediaTarget, LegacyMigrationService, TargetSyncService

### Community 9 - "MediaAssetsController"
Cohesion: 0.09
Nodes (7): MediaAssetsController, generate_slug(), register_in_video_assets(), save_transcript_dossier(), SiteSyncService, sync_asset!(), SyncValidatorService

### Community 10 - "properties"
Cohesion: 0.17
Nodes (12): minimum, type, minimum, type, minimum, type, failed, processed (+4 more)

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
Cohesion: 0.05
Nodes (15): ApiController, ApplicationController, Base, DashboardController, LiveStreamController, OperationsController, Mutations, Mutations::UpdateMediaAsset (+7 more)

### Community 17 - "1. GraphQL API (`/graphql`)"
Cohesion: 0.17
Nodes (11): 1. GraphQL API (`/graphql`), 2. REST & SSE Endpoints, 3. Schema Definitions, Example Mutations, Example Queries, Interactive GraphiQL IDE, Media Pipeline API Reference, Media Targets with Nested Assets (+3 more)

### Community 19 - "media_intelligence_service.rb"
Cohesion: 0.26
Nodes (8): IntelligenceController, ApplicationController, ask(), clean_output(), format_timestamp(), MediaIntelligenceService, summarize_asset(), MediaSearchService

### Community 20 - "telemetry"
Cohesion: 0.20
Nodes (10): type, type, collector_online, endpoint, telemetry, properties, required, type (+2 more)

### Community 22 - "MediaPipelineSchema"
Cohesion: 0.20
Nodes (3): GraphqlController, MediaPipelineSchema, Schema

### Community 23 - "Mutations::SyncTargets"
Cohesion: 0.40
Nodes (3): Mutations, Mutations::SyncTargets, BaseMutation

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
Nodes (3): Types, Types::MediaAssetType, BaseObject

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

### Community 75 - "post-commit"
Cohesion: 0.40
Nodes (4): post-commit script, GRAPHIFY_CHANGED, GRAPHIFY_REBUILD_LOG, PYTHONHASHSEED

### Community 150 - "env_val"
Cohesion: 0.06
Nodes (31): bind_host(), cloud_base(), cloud_root_pattern(), cooldown_state_file(), credentials_paths(), dehum_archive_dir(), dehum_root(), drive_credentials_paths() (+23 more)

### Community 151 - "required"
Cohesion: 0.20
Nodes (10): required, host, port, queues, quota, recent_events, service, targets (+2 more)

### Community 152 - "Mutations::TriggerScan"
Cohesion: 0.40
Nodes (3): Mutations, Mutations::TriggerScan, BaseMutation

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

### Community 161 - "enum"
Cohesion: 0.25
Nodes (11): status, required, enum, type, blocked, failed, pending, processed (+3 more)

### Community 163 - "ephemerality_service.rb"
Cohesion: 0.60
Nodes (5): EphemeralityService, evergreen_asset?(), evergreen_video_ids_for(), extract_video_id(), reconcile!()

### Community 164 - "Media Pipeline Architecture & System Boundaries"
Cohesion: 0.40
Nodes (4): 1. Clean System Boundaries, 2. Telemetry and Golden Signals, 3. Storage Hierarchy and Zero Disk Waste, Media Pipeline Architecture & System Boundaries

### Community 167 - "quota"
Cohesion: 0.50
Nodes (4): quota, required, type, in_cooldown

### Community 168 - "youtube_quota_service.rb"
Cohesion: 0.39
Nodes (7): clear_cooldown!(), in_cooldown?(), next_reset_time(), notify_cooldown!(), record_cooldown!(), unblock_expired_assets!(), unblock_maildir_queues!()

### Community 173 - "status.schema.json"
Cohesion: 0.33
Nodes (5): description, $id, $schema, title, type

### Community 175 - "audit_report"
Cohesion: 0.67
Nodes (3): audit_report(), safe_anchored_path?(), validate!()

### Community 176 - "blocked"
Cohesion: 0.67
Nodes (3): minimum, type, blocked

### Community 177 - "pending"
Cohesion: 0.67
Nodes (3): minimum, type, pending

## Knowledge Gaps
- **139 isolated node(s):** `RetroactiveEnrichmentService`, `ApplicationHelper`, `type`, `type`, `type` (+134 more)
  These have ≤1 connection - possible missing edges or undocumented components. (Counts symbols only; 461 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)
- **35 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `MediaAsset` connect `MediaAsset` to `PipelineConfigService`, `YoutubeClient`, `ephemerality_service.rb`, `transcript_chunker_service.rb`, `ScanIntakeQueuesJob`, `operations_health_service.rb`, `MediaTarget`, `MediaAssetsController`, `GeolocationBackfillService`, `youtube_quota_service.rb`, `.handle_tool_call`?**
  _High betweenness centrality (0.092) - this node is a cross-community bridge._
- **Why does `PipelineConfigService` connect `PipelineConfigService` to `YoutubeClient`, `ScanIntakeQueuesJob`, `operations_health_service.rb`, `youtube_quota_service.rb`, `.handle_tool_call`, `MediaAsset`, `pipeline_config_service.rb`?**
  _High betweenness centrality (0.073) - this node is a cross-community bridge._
- **Why does `MediaTarget` connect `MediaTarget` to `PipelineConfigService`, `ScanIntakeQueuesJob`, `operations_health_service.rb`, `MediaAssetsController`, `AddMediaAssetsCountToMediaTargets`, `.handle_tool_call`, `MediaAsset`, `Mutations::SyncTargets`?**
  _High betweenness centrality (0.021) - this node is a cross-community bridge._
- **What connects `RetroactiveEnrichmentService`, `ApplicationHelper`, `type` to the rest of the system?**
  _139 weakly-connected nodes found - possible documentation gaps or missing edges._
- **Should `PipelineConfigService` be split into smaller, more focused modules?**
  _Cohesion score 0.14285714285714285 - nodes in this community are weakly interconnected._
- **Should `YoutubeClient` be split into smaller, more focused modules?**
  _Cohesion score 0.06676342525399129 - nodes in this community are weakly interconnected._
- **Should `transcript_chunker_service.rb` be split into smaller, more focused modules?**
  _Cohesion score 0.10144927536231885 - nodes in this community are weakly interconnected._