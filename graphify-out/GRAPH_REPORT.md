# Graph Report - media-pipeline  (2026-10-26)

## Corpus Check
- 196 files · ~72,558 words
- Verdict: corpus is large enough that graph structure adds value.

## Summary
- 801 nodes · 913 edges · 150 communities (45 shown, 28 thin omitted)
- Extraction: 100% EXTRACTED · 0% INFERRED · 0% AMBIGUOUS
- Token cost: 0 input · 0 output

## Graph Freshness
- Built from commit: `9a630967`
- Run `git rev-parse HEAD` and compare to check if the graph is stale.
- Run `graphify update .` after code changes (no API cost).

## Community Hubs (Navigation)
- MediaAsset
- required
- YoutubeClient
- Subcommands
- .index
- ScanIntakeQueuesJob
- properties
- ApplicationRecord
- MediaTarget
- MediaAssetsController
- properties
- 2. Core Operational Tenets
- GoogleDriveClient
- TranscriptEnrichmentService
- mp-svc
- 4. Key Logic Contracts & Edge Case Defenses
- MediaPipelineSchema
- 1. GraphQL API (`/graphql`)
- enum
- transcript_chunker_service.rb
- telemetry
- SolidQueueOtel
- SoundAboveCurriculumService
- youtube_quota_service.rb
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

## God Nodes (most connected - your core abstractions)
1. `MediaAsset` - 49 edges
2. `YoutubeClient` - 18 edges
3. `ProcessMediaAssetJob` - 17 edges
4. `MediaAssetsController` - 16 edges
5. `ScanIntakeQueuesJob` - 15 edges
6. `MediaTarget` - 14 edges
7. `PipelineConfigService` - 13 edges
8. `GoogleDriveClient` - 12 edges
9. `TranscriptEnrichmentService` - 12 edges
10. `required` - 11 edges

## Surprising Connections (you probably didn't know these)
- `reconcile!()` --calls--> `MediaAsset`  [EXTRACTED]
  app/services/ephemerality_service.rb → app/models/media_asset.rb
- `AhoyDashboardController` --inherits--> `ApplicationController`  [EXTRACTED]
  app/controllers/ahoy_dashboard_controller.rb → app/controllers/application_controller.rb
- `GraphqlController` --inherits--> `ApplicationController`  [EXTRACTED]
  app/controllers/graphql_controller.rb → app/controllers/application_controller.rb
- `IntelligenceController` --inherits--> `ApplicationController`  [EXTRACTED]
  app/controllers/intelligence_controller.rb → app/controllers/application_controller.rb
- `MediaAssetsController` --inherits--> `ApplicationController`  [EXTRACTED]
  app/controllers/media_assets_controller.rb → app/controllers/application_controller.rb

## Import Cycles
- None detected.

## Communities (150 total, 28 thin omitted)

### Community 0 - "MediaAsset"
Cohesion: 0.05
Nodes (12): Mutations, Mutations::RetryAsset, BaseMutation, Mutations, Mutations::UpdateMediaAsset, BaseMutation, BaseObject, Types (+4 more)

### Community 1 - "required"
Cohesion: 0.05
Nodes (45): description, type, $id, required, type, type, properties, host (+37 more)

### Community 2 - "YoutubeClient"
Cohesion: 0.08
Nodes (9): ProcessMediaAssetJob, EphemeralityService, reconcile!(), enrich_asset!(), RetroactiveEnrichmentService, VideoMetadataExtractor, YoutubeClient, YoutubeClient::QuotaExceededError (+1 more)

### Community 3 - "Subcommands"
Cohesion: 0.05
Nodes (36): 1. Clean System Boundaries, 2. Telemetry and Golden Signals, 3. Storage Hierarchy and Zero Disk Waste, Media Pipeline Architecture & System Boundaries, 1. `mp-status`, 2. `mp-scan`, 3. `mp-sync`, 4. `mp-backup` (+28 more)

### Community 4 - ".index"
Cohesion: 0.08
Nodes (8): ApiController, ApplicationController, Base, DashboardController, LiveStreamController, PipelineConfigService, PipelineStatusService, YoutubeQuotaService

### Community 5 - "ScanIntakeQueuesJob"
Cohesion: 0.07
Nodes (16): OperationsController, Mutations, Mutations::TriggerScan, BaseMutation, ApplicationJob, Base, IndexMediaAssetsJob, ScanIntakeQueuesJob (+8 more)

### Community 6 - "properties"
Cohesion: 0.07
Nodes (38): minimum, type, type, type, type, type, properties, type (+30 more)

### Community 7 - "ApplicationRecord"
Cohesion: 0.07
Nodes (17): AhoyDashboardController, IntelligenceController, Ahoy::Event, Ahoy::Visit, ApplicationRecord, Base, MediaAssetChunk, MediaAssetEvent (+9 more)

### Community 8 - "MediaTarget"
Cohesion: 0.10
Nodes (8): Mutations, Mutations::SyncTargets, BaseMutation, MediaTarget, LegacyMigrationService, TargetSyncService, MediaPipelineMcpServer, AddMediaAssetsCountToMediaTargets

### Community 9 - "MediaAssetsController"
Cohesion: 0.12
Nodes (6): MediaAssetsController, generate_slug(), register_in_video_assets(), save_transcript_dossier(), SiteSyncService, sync_asset!()

### Community 10 - "properties"
Cohesion: 0.12
Nodes (16): minimum, type, minimum, type, minimum, type, minimum, type (+8 more)

### Community 11 - "2. Core Operational Tenets"
Cohesion: 0.14
Nodes (13): 1. Executive Summary & Purpose, 2. Core Operational Tenets, 3. System Context & Component Topology, 4. Key Publishing Tracks & Content Calibration, 5. Non-Negotiable Engineering Constraints, Media Pipeline System: Purpose Specification & Core Mission, Tenet 1: Zero Permanent Local Disk Footprint (Zero Disk Waste), Tenet 2: Strict Single-Worker Serial Concurrency (1-Item WIP Limit) (+5 more)

### Community 14 - "mp-svc"
Cohesion: 0.51
Nodes (12): mp-service script, mp-svc script, check_status(), get_uid(), install_service(), restart_service(), run_doctor(), show_help() (+4 more)

### Community 15 - "4. Key Logic Contracts & Edge Case Defenses"
Cohesion: 0.15
Nodes (12): 1. Architectural Blueprint & Scripts Overview, 1. In-Flight Upload Stability Guard, 2. Directory & Queue Topology (Maildir Discipline), 2. Upstream YouTube Quota Management and Cooldown, 3. Self-Healing Process Liveness and Stranded File Recovery, 3. Substate Lifecycle & State Machine, 4. Key Logic Contracts & Edge Case Defenses, 4. Zero Permanent Local Footprint Eviction (+4 more)

### Community 16 - "MediaPipelineSchema"
Cohesion: 0.20
Nodes (3): GraphqlController, MediaPipelineSchema, Schema

### Community 17 - "1. GraphQL API (`/graphql`)"
Cohesion: 0.17
Nodes (11): 1. GraphQL API (`/graphql`), 2. REST & SSE Endpoints, 3. Schema Definitions, Example Mutations, Example Queries, Interactive GraphiQL IDE, Media Pipeline API Reference, Media Targets with Nested Assets (+3 more)

### Community 18 - "enum"
Cohesion: 0.25
Nodes (11): status, required, enum, type, blocked, failed, pending, processed (+3 more)

### Community 19 - "transcript_chunker_service.rb"
Cohesion: 0.31
Nodes (8): index_all_unindexed!(), index_asset!(), chunk(), chunk_plain_text(), chunk_vtt(), parse_seconds(), parse_vtt(), TranscriptChunkerService

### Community 20 - "telemetry"
Cohesion: 0.20
Nodes (10): type, type, collector_online, endpoint, telemetry, properties, required, type (+2 more)

### Community 23 - "youtube_quota_service.rb"
Cohesion: 0.43
Nodes (4): clear_cooldown!(), in_cooldown?(), unblock_expired_assets!(), unblock_maildir_queues!()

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

## Knowledge Gaps
- **137 isolated node(s):** `ApplicationHelper`, `application`, `RetroactiveEnrichmentService`, `$schema`, `$id` (+132 more)
  These have ≤1 connection - possible missing edges or undocumented components. (Counts symbols only; 404 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)
- **28 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `MediaAsset` connect `MediaAsset` to `YoutubeClient`, `.index`, `ScanIntakeQueuesJob`, `ApplicationRecord`, `MediaTarget`, `MediaAssetsController`, `transcript_chunker_service.rb`, `youtube_quota_service.rb`?**
  _High betweenness centrality (0.081) - this node is a cross-community bridge._
- **Why does `ApplicationController` connect `.index` to `MediaPipelineSchema`, `MediaAssetsController`, `ScanIntakeQueuesJob`, `ApplicationRecord`?**
  _High betweenness centrality (0.022) - this node is a cross-community bridge._
- **Why does `properties` connect `required` to `telemetry`, `properties`?**
  _High betweenness centrality (0.015) - this node is a cross-community bridge._
- **What connects `ApplicationHelper`, `application`, `RetroactiveEnrichmentService` to the rest of the system?**
  _137 weakly-connected nodes found - possible documentation gaps or missing edges._
- **Should `MediaAsset` be split into smaller, more focused modules?**
  _Cohesion score 0.05180388529139685 - nodes in this community are weakly interconnected._
- **Should `required` be split into smaller, more focused modules?**
  _Cohesion score 0.04541062801932367 - nodes in this community are weakly interconnected._
- **Should `YoutubeClient` be split into smaller, more focused modules?**
  _Cohesion score 0.08383838383838384 - nodes in this community are weakly interconnected._