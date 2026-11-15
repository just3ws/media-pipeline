# Graph Report - media-pipeline  (2026-11-15)

## Corpus Check
- cluster-only mode — file stats not available

## Summary
- 2286 nodes · 2840 edges · 361 communities (134 shown, 79 thin omitted)
- Extraction: 100% EXTRACTED · 0% INFERRED · 0% AMBIGUOUS · INFERRED: 11 edges (avg confidence: 0.85)
- Token cost: 0 input · 0 output

## Graph Freshness
- Built from commit: `0dc31589`
- Run `git rev-parse HEAD` and compare to check if the graph is stale.
- Run `graphify update .` after code changes (no API cost).

## Community Hubs (Navigation)
- panoramic_trail_service.rb
- PipelineConfigService
- site_sync_service.rb
- MediaAsset
- MediaStaging
- DailyActivityReportService
- Panoramic View: Media Publication Pipeline Cartography
- env_val
- Process
- setup-matt-pocock-skills/SKILL.md
- Triage
- PatreonCompanionPostService
- PanoramicFlowDefinition
- round_robin_publish_selector_service.rb
- AGENTS.md: Media Pipeline Agent Profile & Architecture
- Subcommands
- What You Must Do When Invoked
- MediaAssetsController
- tdd/SKILL.md
- StagingPromotionService
- ScanIntakeQueuesJob
- SentimentInsightClassifierService
- Service Administration
- properties
- properties
- properties
- properties
- Architecture and public-readiness assessment: November 14, 2026
- required
- .index
- MediaTarget
- 2. Core Operational Tenets
- properties
- enum
- pipeline_operations_service.rb
- required
- youtube_request_logger_service.rb
- Operator Cancellation and POSIX Signal Recovery Plan
- Panoramic Workflow Comparison, SLI Collection, and SLOs
- Enrich / Publish Lane Partition Specification
- Media Pipeline Owner's Manual
- null
- PublishDispatchJob
- GoogleDriveClient
- PanoramicRunVisualizer
- PipelineInventoryService
- TranscriptEnrichmentService
- 4. Key Logic Contracts & Edge Case Defenses
- Diagnose
- Process
- Admin::OperationsController
- .compare
- .payload
- MediaPublicationContract
- PanoramicFlowRegistry
- mp-service
- mp-svc
- 1. GraphQL API (`/graphql`)
- Media Pipeline Workflow Map
- README.md
- .report
- .evaluate_policy
- ProcessMediaAssetJob
- media_content_identity_service.rb
- Panoramic View Public Tracer
- telemetry
- Media Publication Pipeline
- graphify reference: extra exports and benchmark
- CONTEXT.md Format
- System Cartography & Schema Topology
- to-prd/SKILL.md
- Writing Skills
- .execute
- ValidateSyncStateJob
- PanoramicController
- ApplicationJob
- MediaEnrichmentSteps
- PanoramicBpmnExporter
- PanoramicDiagramRenderer
- media_pipeline_coordinated_copy.swift
- SolidQueueOtel
- GEMINI.md: Gemini CLI & Antigravity Project Guidance
- Dependency categories
- PublishMediaAssetJob
- index_asset!
- VideoReconciliationService
- 8. End-to-end completion plan
- During the session
- HTML Report Format
- /ponytail — Reducing Premature Technical Debt
- MediaPipelineSchema
- CanonicalTranscriptionEnqueueService
- intake_quarantine_service.rb
- SoundAboveCurriculumService
- mp-devtools
- graphify reference: query, path, explain
- ADR Format
- Diagram patterns
- Process
- Media Pipeline Operator
- ApplicationController
- Types
- MediaAssetChunk
- cadence_analyzer_service.rb
- ephemerality_service.rb
- GeolocationBackfillService
- transcript_chunker_service.rb
- caveman/SKILL.md
- Process
- Language
- Panoramic View
- IntelligenceController
- Mutations::RetryAsset
- Mutations::SyncTargets
- Mutations::TriggerScan
- Mutations::UpdateMediaAsset
- Types::MediaTargetType
- media_intelligence_service.rb
- .handle_tool_call
- Ahoy::Store
- AI Surface & Multi-Agent Integration Guide
- Editorial and companion-publication audit: November 14, 2026
- Media Pipeline Feature Migration & Parity Audit Matrix
- Pending intake safety
- status_source
- post-commit
- mcp.json
- hitl-loop.template.sh
- graphify reference: add a URL and watch a folder
- graphify reference: commit hook and native AGENTS.md integration
- graphify reference: incremental update and cluster-only
- Media Metadata Curator
- DashboardController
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
- IndexMediaAssetsJob
- EditorialReview
- CanonicalTranscriptionStatusService
- DatabaseBackupService
- MediaIdentityBackfillService
- MediaPipeline
- mp-001 - Add-Ruby-4.0-Data.define-and-RBS-4.2-seam-contracts-for-ZtranscribeClient-and-pipeline-stages.md
- mp-002 - Emit-Rails-C4-components-into-groma-architecture.json.md
- ActivateMediaPublicationV2
- AddEditorialReviewAndEvergreenIntent
- Issue Tracker: Backlog.md CLI (`backlog`) & Groma.md (`groma`)
- Lifecycle Gap Closure
- post-checkout
- pull_request_template.md
- graphify reference: GitHub clone and cross-repo merge
- graphify reference: transcribe video and audio
- Media Pipeline Auditor
- EphemeralitySweepJob
- ApplicationMailer
- audit_report
- mp
- CreateMediaTargets
- CreateMediaAssets
- AddPublicationAndLessonsToMediaAssets
- AddContextToMediaTargets
- CreateMediaAssetHistory
- CreateAhoyVisitsAndEvents
- AddExifAndSyncStateToMediaAssets
- AddMediaAssetsCountToMediaTargets
- ChangeFileSizeBytesToBigintInMediaAssets
- CreateMediaAssetChunks
- RemoveRedundantDuplicateIndexes
- AddEvergreenToMediaAssets
- AddYoutubeUploadSessionUrlToMediaAssets
- AddTranscriptionPromptToMediaTargets
- AddTestOnlyToMediaTargets
- CreatePanoramicRunMeasurements
- AddPanoramicPathDuration
- AddMediaContentIdentity
- AddMediaCancellationRequest
- AddDefaultAudioLanguageToMediaTargets
- CreateDailyActivityReports
- AddEvergreenRequestedToMediaAssets
- Domain & Architecture Navigation (`media-pipeline`)
- Triage Labels
- Panoramic View calibration snapshots
- index.md
- extraction-spec.md
- application_helper.rb
- controllers/application.js
- mp-corrupt
- mp-fmt
- mp-lint
- mp-panoramic
- mp-typecheck
- mp-verify
- subprocess-bundler-isolation.md
- commit-msg
- pre-commit
- pre-push
- controllers-application.md
- javascript-application.md
- RTK.md
- media/README.md
- ApplicationController

## God Nodes (most connected - your core abstractions)
1. `MediaAsset` - 109 edges
2. `PipelineConfigService` - 56 edges
3. `env_val()` - 36 edges
4. `YoutubeClient` - 29 edges
5. `MediaTarget` - 27 edges
6. `MediaAssetsController` - 25 edges
7. `YoutubeQuotaService` - 23 edges
8. `PanoramicFlowDefinition` - 23 edges
9. `Subcommands` - 23 edges
10. `ScanIntakeQueuesJob` - 19 edges

## Surprising Connections (you probably didn't know these)
- `PipelineConfigService` --references--> `state_file()`  [EXTRACTED]
  app/services/pipeline_config_service.rb → app/services/round_robin_publish_selector_service.rb
- `PipelineConfigService` --references--> `log_file()`  [EXTRACTED]
  app/services/pipeline_config_service.rb → app/services/youtube_request_logger_service.rb
- `PipelineConfigService` --calls--> `check_binaries()`  [EXTRACTED]
  app/services/pipeline_config_service.rb → app/services/ztranscribe_subsystem_health_service.rb
- `fallback_target_id()` --references--> `MediaAsset`  [EXTRACTED]
  app/services/round_robin_publish_selector_service.rb → app/models/media_asset.rb
- `ApplicationController` --inherits--> `AhoyDashboardController`  [EXTRACTED]
  app/controllers/application_controller.rb → app/controllers/ahoy_dashboard_controller.rb

## Import Cycles
- None detected.

## Communities (361 total, 79 thin omitted)

### Community 0 - "panoramic_trail_service.rb"
Cohesion: 0.05
Nodes (45): AhoyDashboardController, Ahoy::Event, Ahoy::Visit, ApplicationRecord, Base, MediaAssetEvent, MediaAssetVersion, PanoramicObservation (+37 more)

### Community 1 - "PipelineConfigService"
Cohesion: 0.07
Nodes (29): daemon_statuses(), probe_http(), queue_metrics(), quota_metrics(), PipelineConfigService, StandardError, YoutubeClient, YoutubeClient::QuotaExceededError (+21 more)

### Community 3 - "site_sync_service.rb"
Cohesion: 0.07
Nodes (21): enrich_asset!(), RetroactiveEnrichmentService, atomic_write(), generate_slug(), load_video_manifest!(), StandardError, register_in_video_assets(), remove_private_interviews!() (+13 more)

### Community 4 - "MediaAsset"
Cohesion: 0.06
Nodes (5): MediaAsset, ApplicationRecord, find_asset(), find_asset(), find_asset()

### Community 5 - "MediaStaging"
Cohesion: 0.08
Nodes (11): MediaLaneFailure, MediaStaging, MediaStaging::StagingDeferred, StandardError, HydrateMediaAssetJob, MediaInterruptionRecoveryService, MediaRecoveryService, PanoramicTrailService (+3 more)

### Community 6 - "DailyActivityReportService"
Cohesion: 0.07
Nodes (10): ApiController, ApplicationController, DailyActivityReportJob, DailyActivityReport, backfill(), DailyActivityReportService, generate_report(), reports_dir() (+2 more)

### Community 7 - "Panoramic View: Media Publication Pipeline Cartography"
Cohesion: 0.05
Nodes (34): 1. Spatial Topology, 2. Temporal Lifecycle, 3. Telemetry and Evidence, 4. Failure and Recovery Invariants, Cancellation contract rollout, Content identity and duplication, Continuity of Care: The Shift Handoff Protocol, Operational invariants (+26 more)

### Community 8 - "env_val"
Cohesion: 0.06
Nodes (35): bind_host(), cloud_bases(), cloud_root_pattern(), cloud_root_patterns(), cooldown_state_file(), credentials_paths(), daily_reports_dir(), dehum_archive_dir() (+27 more)

### Community 9 - "Process"
Cohesion: 0.07
Nodes (28): 1. State the question, 2. Pick the language, 3. Isolate the logic in a portable module, 4. Build the smallest TUI that exposes the state, 5. Make it runnable in one command, 6. Hand it over, 7. Capture the answer, Anti-patterns (+20 more)

### Community 10 - "setup-matt-pocock-skills/SKILL.md"
Cohesion: 0.06
Nodes (25): Before exploring, read these, Domain Docs, File structure, Flag ADR conflicts, Use the glossary's vocabulary, Conventions, Issue tracker: GitHub, When a skill says "fetch the relevant ticket" (+17 more)

### Community 11 - "Triage"
Cohesion: 0.06
Nodes (28): Bad agent brief, Behavioral, not procedural, Complete acceptance criteria, Durability over precision, Examples, Explicit scope boundaries, Good agent brief (bug), Good agent brief (enhancement) (+20 more)

### Community 12 - "PatreonCompanionPostService"
Cohesion: 0.08
Nodes (9): generate_post(), PatreonCompanionPostService, stage_post!(), dispatch!(), PostPublishDispatcher, PostPublishResult, PostPublishResult::Failed, PostPublishResult::Skipped (+1 more)

### Community 13 - "PanoramicFlowDefinition"
Cohesion: 0.09
Nodes (5): PanoramicFlowDefinition, default(), definitions(), fetch(), for_target()

### Community 14 - "round_robin_publish_selector_service.rb"
Cohesion: 0.10
Nodes (22): audit_recent(), empty_report(), PanoramicMultiPlaylistVerifier, PanoramicMultiPlaylistVerifier::SequenceViolation, StandardError, verify_sequence(), audit_configuration(), PanoramicSequenceSchedulerVerifier (+14 more)

### Community 15 - "AGENTS.md: Media Pipeline Agent Profile & Architecture"
Cohesion: 0.08
Nodes (25): 1. Place in the Ecosystem, 2. Where to Find Information & Context, 3. How to Get Help & Diagnostics, 4. Required Invariants & Ground Truth, 5. Background Jobs & Two-Lane Decoupled Workflow, 6. Pre-Commit Verification Contract, Agent guardrails for user-directed publication, AGENTS.md: Media Pipeline Agent Profile & Architecture (+17 more)

### Community 16 - "Subcommands"
Cohesion: 0.08
Nodes (25): 10. `mp-verify`, 11. `mp-panoramic`, 12. `mp-playlists`, 13. `mp-languages`, 14. `mp-quota`, 15. `mp-query` (alias: `mp-queue`), 16. `mp-retry`, 17. `mp-resume` (+17 more)

### Community 17 - "What You Must Do When Invoked"
Cohesion: 0.08
Nodes (24): For /graphify add and --watch, For /graphify query, For the commit hook and native AGENTS.md integration, For --update and --cluster-only, /graphify, Honesty Rules, Interpreter guard for subcommands, Part A - Structural extraction for code files (+16 more)

### Community 19 - "tdd/SKILL.md"
Cohesion: 0.09
Nodes (17): Deep Modules, Interface Design for Testability, Designing for Mockability, When to Mock, Refactor Candidates, 1. Planning, 2. Tracer Bullet, 3. Incremental Loop (+9 more)

### Community 20 - "StagingPromotionService"
Cohesion: 0.16
Nodes (8): MediaContentIdentityService, format_size(), inspect_file(), load_companion_context(), parse_recording_date(), promote(), promote_all(), StagingPromotionService

### Community 21 - "ScanIntakeQueuesJob"
Cohesion: 0.13
Nodes (4): OperationsController, ApplicationController, ApplicationJob, ScanIntakeQueuesJob

### Community 22 - "SentimentInsightClassifierService"
Cohesion: 0.17
Nodes (4): analyze(), analyze_asset(), empty_result(), SentimentInsightClassifierService

### Community 23 - "Service Administration"
Cohesion: 0.09
Nodes (20): Decisions, Editorial and publication review, Evergreen and privacy meanings, Required checks for publication, 1. YouTube Quota Cooldown, 2. Retrying Failed Jobs, Database Backups, Failure Redress (+12 more)

### Community 24 - "properties"
Cohesion: 0.09
Nodes (22): minimum, type, minimum, type, minimum, type, minimum, type (+14 more)

### Community 25 - "properties"
Cohesion: 0.10
Nodes (21): minimum, type, type, daily_budget, in_cooldown, remaining_units, spent_today, video_insert_calls_remaining (+13 more)

### Community 26 - "properties"
Cohesion: 0.10
Nodes (20): minimum, type, type, type, properties, type, asset_count, elapsed_seconds (+12 more)

### Community 27 - "properties"
Cohesion: 0.10
Nodes (20): properties, required, type, maximum, minimum, type, type, health (+12 more)

### Community 28 - "Architecture and public-readiness assessment: November 14, 2026"
Cohesion: 0.11
Nodes (16): 1. Clean System Boundaries, 2. Telemetry and Golden Signals, 3. Storage Hierarchy and Zero Disk Waste, 4. Publication contracts, Media Pipeline Architecture & System Boundaries, Context and scope, Deferred work, Invariants (+8 more)

### Community 29 - "required"
Cohesion: 0.12
Nodes (19): required, type, recent_events, targets, items, type, items, items (+11 more)

### Community 31 - "MediaTarget"
Cohesion: 0.15
Nodes (5): MediaTarget, LegacyMigrationService, storage_conventions_report(), count_staged(), TargetSyncService

### Community 32 - "2. Core Operational Tenets"
Cohesion: 0.11
Nodes (17): 1. Executive Summary & Purpose, 2. Core Operational Tenets, 3. System Context & Component Topology, 4. Key Publishing Tracks & Content Calibration, 5. Non-Negotiable Engineering Constraints, Content identity and explicit reprocessing, Lifecycle administration contract, Media Pipeline System: Purpose Specification & Core Mission (+9 more)

### Community 33 - "properties"
Cohesion: 0.12
Nodes (17): type, type, properties, host, port, queues, quota, service (+9 more)

### Community 34 - "enum"
Cohesion: 0.16
Nodes (17): enum, status, required, enum, type, ACTIVE, blocked, failed (+9 more)

### Community 35 - "pipeline_operations_service.rb"
Cohesion: 0.25
Nodes (15): categorize_blocked_reason(), determine_recovery_strategy(), dispatch_enriched_asset(), dispatch_pending_asset(), find_asset(), find_physical_source(), PipelineOperationsService, queue_report() (+7 more)

### Community 36 - "required"
Cohesion: 0.12
Nodes (15): description, $id, required, $schema, title, type, host, port (+7 more)

### Community 37 - "youtube_request_logger_service.rb"
Cohesion: 0.22
Nodes (12): append_entry(), each_line_reverse(), extract_params(), generate_optimization_insights(), has_close_calls?(), log_file(), log_request(), read_entries() (+4 more)

### Community 38 - "Operator Cancellation and POSIX Signal Recovery Plan"
Cohesion: 0.13
Nodes (14): 1. Preserve source identity and clarify residency, 2. Add explicit, reversible operator cancellation, 3. Define POSIX signal handling and recovery, 4. Make Panoramic View represent dispositions accurately, 5. Apply cancellation to the confirmed throwaway recordings, Acceptance checks, Activation update, Backfill and recovery follow-up (+6 more)

### Community 39 - "Panoramic Workflow Comparison, SLI Collection, and SLOs"
Cohesion: 0.13
Nodes (15): Acceptance criteria, Add a Panoramic path, Application and integration pattern mapping, Baseline before this implementation, Dashboard and operator tools, Domain identifiers, Implementation sequence, Implemented in this slice (+7 more)

### Community 40 - "Enrich / Publish Lane Partition Specification"
Cohesion: 0.14
Nodes (13): 1. Problem, 2. Decision, 3. Seams and compatibility, 4. Configuration (NIST SP 800-53 CM-6), 5. Surfaces, 6. Live state backfill, 7. Acceptance, Enrich / Publish Lane Partition Specification (+5 more)

### Community 41 - "Media Pipeline Owner's Manual"
Cohesion: 0.14
Nodes (13): At a glance, Channel and playlist setup, Later implementation checklist, Launchd, services, ports, and URLs, Lifecycle invariants, Media Pipeline Owner's Manual, One-time authorization and access, Owner identity and project lineage (+5 more)

### Community 42 - "null"
Cohesion: 0.20
Nodes (14): type, error, reason, resets_at, target, title, video_id, type (+6 more)

### Community 43 - "PublishDispatchJob"
Cohesion: 0.22
Nodes (4): PublishDispatchJob, resume_publishing(), RoundRobinPublishSelectorService, YoutubeUploadReconciliationService

### Community 46 - "PipelineInventoryService"
Cohesion: 0.27
Nodes (3): PipelineInventoryService, PipelineInventoryService::InventoryItem, PipelineInventoryService::SourceAuditItem

### Community 48 - "4. Key Logic Contracts & Edge Case Defenses"
Cohesion: 0.15
Nodes (12): 1. Architectural Blueprint & Scripts Overview, 1. In-Flight Upload Stability Guard, 2. Directory & Queue Topology (Maildir Discipline), 2. Upstream YouTube Quota Management and Cooldown, 3. Self-Healing Process Liveness and Stranded File Recovery, 3. Substate Lifecycle & State Machine, 4. Key Logic Contracts & Edge Case Defenses, 4. Zero Permanent Local Footprint Eviction (+4 more)

### Community 49 - "Diagnose"
Cohesion: 0.17
Nodes (11): Diagnose, Iterate on the loop itself, Non-deterministic bugs, Phase 1 — Build a feedback loop, Phase 2 — Reproduce, Phase 3 — Hypothesise, Phase 4 — Instrument, Phase 5 — Fix + regression test (+3 more)

### Community 50 - "Process"
Cohesion: 0.17
Nodes (11): 1. Gather context, 2. Explore the codebase (optional), 3. Draft vertical slices, 4. Quiz the user, 5. Publish the issues to the issue tracker, Acceptance criteria, Blocked by, Parent (+3 more)

### Community 51 - "Admin::OperationsController"
Cohesion: 0.18
Nodes (4): Admin, Admin::OperationsController, CloudStagingService, IntakeQuarantineService

### Community 52 - ".compare"
Cohesion: 0.26
Nodes (4): PanoramicComparisonService, PanoramicComparisonService::IncompatibleRuns, StandardError, PanoramicRunQueryService

### Community 53 - ".payload"
Cohesion: 0.17
Nodes (3): BaseObject, Types, Types::QueryType

### Community 54 - "MediaPublicationContract"
Cohesion: 0.17
Nodes (6): MediaPublicationContract, MediaPublicationContract::Error, MediaPublicationContract::Metadata, MediaPublicationContract::Transcript, MediaPublicationContract::Upload, StandardError

### Community 55 - "PanoramicFlowRegistry"
Cohesion: 0.21
Nodes (9): PanoramicFlowRegistry, PanoramicFlowRegistry::UnknownFlow, StandardError, http_get(), PanoramicSubprocessVerifier, proof_call_activity_mappings(), proof_dual_ingress_and_shared_convergence(), proof_flow_contracts() (+1 more)

### Community 56 - "mp-service"
Cohesion: 0.48
Nodes (11): mp-service script, check_status(), get_uid(), install_service(), restart_service(), run_doctor(), show_help(), show_logs() (+3 more)

### Community 57 - "mp-svc"
Cohesion: 0.47
Nodes (11): mp-svc script, check_status(), get_uid(), install_service(), restart_service(), run_doctor(), show_help(), show_logs() (+3 more)

### Community 58 - "1. GraphQL API (`/graphql`)"
Cohesion: 0.17
Nodes (11): 1. GraphQL API (`/graphql`), 2. REST & SSE Endpoints, 3. Schema Definitions, Example Mutations, Example Queries, Interactive GraphiQL IDE, Media Pipeline API Reference, Media Targets with Nested Assets (+3 more)

### Community 59 - "Media Pipeline Workflow Map"
Cohesion: 0.17
Nodes (12): Active cancellation, Asset lifecycle and decision points, Duplicate intake and deliberate reprocessing, Failure paths and safety rules, Implementation map, Media Pipeline Workflow Map, Operator cancellation and interruption, Runtime sequence (+4 more)

### Community 60 - "README.md"
Cohesion: 0.18
Nodes (5): Media Pipeline Entity-Relationship Diagram, State Machine Lifecycle, 1. Software & Code (GNU AGPLv3), 2. Documentation, Architecture & Schemas (CC BY-NC-SA 4.0), Licensing Terms

### Community 61 - ".report"
Cohesion: 0.27
Nodes (3): PanoramicCalibrationService, proof_domain_boundaries_health(), ZtranscribeSubsystemHealthService

### Community 63 - "ProcessMediaAssetJob"
Cohesion: 0.24
Nodes (5): EnrichMediaAssetJob, ApplicationJob, ProcessMediaAssetJob, ProcessMediaAssetJob::StagingDeferred, StagingDeferred

### Community 64 - "media_content_identity_service.rb"
Cohesion: 0.44
Nodes (8): canonical_rank(), duplicate_copy_filename?(), flag_duplicate!(), legacy_candidate?(), local_file_readable?(), promote_to_canonical!(), register!(), resolve_same_size_candidates!()

### Community 65 - "Panoramic View Public Tracer"
Cohesion: 0.20
Nodes (10): Dashboard layout, Evidence limits, Panoramic View Public Tracer, Public playlist, Purpose, Quota and public disclosure, Run procedure, Separate control execution: November 2, 2026 (+2 more)

### Community 66 - "telemetry"
Cohesion: 0.20
Nodes (10): type, type, collector_online, endpoint, telemetry, properties, required, type (+2 more)

### Community 67 - "Media Publication Pipeline"
Cohesion: 0.20
Nodes (10): Architectural Topology, Documentation, Git Hooks, Key Capabilities, Media Publication Pipeline, Platform version, Quality Gates, Linters, and Git Hooks, Running Quality Gates (+2 more)

### Community 68 - "graphify reference: extra exports and benchmark"
Cohesion: 0.22
Nodes (8): graphify reference: extra exports and benchmark, Step 6b - Wiki (only if --wiki flag), Step 7 - Neo4j export (only if --neo4j or --neo4j-push flag), Step 7a - FalkorDB export (only if --falkordb or --falkordb-push flag), Step 7b - SVG export (only if --svg flag), Step 7c - GraphML export (only if --graphml flag), Step 7d - MCP server (only if --mcp flag), Step 8 - Token reduction benchmark (only if total_words > 5000)

### Community 69 - "CONTEXT.md Format"
Cohesion: 0.22
Nodes (6): CONTEXT.md Format, Rules, Single vs multi-context repos, Structure, Domain awareness, File structure

### Community 70 - "System Cartography & Schema Topology"
Cohesion: 0.22
Nodes (8): 1. Core Principles, 2. Standard Workflows by Application, 3. C4 Architecture & AST Graph Integration (`Groma.md` + `graphify`), 4. System Map Documentation, Context Engine (`~/my/context-engine`), Hallway (`~/github.com/just3ws/hallway`), System Cartography & Schema Topology, WWWorkRemote (`~/github.com/wwworkremote/wwworkremote`)

### Community 71 - "to-prd/SKILL.md"
Cohesion: 0.22
Nodes (8): Further Notes, Implementation Decisions, Out of Scope, Problem Statement, Process, Solution, Testing Decisions, User Stories

### Community 72 - "Writing Skills"
Cohesion: 0.22
Nodes (8): Description Requirements, Process, Review Checklist, SKILL.md Template, Skill Structure, When to Add Scripts, When to Split Files, Writing Skills

### Community 76 - "ApplicationJob"
Cohesion: 0.22
Nodes (4): ApplicationJob, Base, MaintenanceVacuumJob, PanoramicSloEvaluationJob

### Community 80 - "media_pipeline_coordinated_copy.swift"
Cohesion: 0.25
Nodes (8): CopyFailure, fail(), CustomStringConvertible, Darwin, Error, Foundation, Never, String

### Community 82 - "GEMINI.md: Gemini CLI & Antigravity Project Guidance"
Cohesion: 0.22
Nodes (8): Ecosystem Context & Lateral Information Retrieval, GEMINI.md: Gemini CLI & Antigravity Project Guidance, How to Get Help & Diagnostics, How to Query Knowledge & Code Graphs, Non-Negotiable Canonical Entity Naming & Ground Truth, Required Project Context, The Ponytail Principle: Reducing Premature Technical Debt, Verification Gates & Quality Contracts

### Community 83 - "Dependency categories"
Cohesion: 0.25
Nodes (8): 1. In-process, 2. Local-substitutable, 3. Remote but owned (Ports & Adapters), 4. True external (Mock), Deepening, Dependency categories, Seam discipline, Testing strategy: replace, don't layer

### Community 84 - "PublishMediaAssetJob"
Cohesion: 0.36
Nodes (3): PublishMediaAssetJob, ApplicationJob, EphemeralityService

### Community 85 - "index_asset!"
Cohesion: 0.29
Nodes (4): index_all_unindexed!(), index_asset!(), EmbeddingService, TranscriptChunkerService

### Community 87 - "8. End-to-end completion plan"
Cohesion: 0.25
Nodes (8): 8. End-to-end completion plan, Phase 0: Preserve and reconcile in-flight work, Phase 1: Make intake recoverable and operator-controlled, Phase 2: Harden pipeline and publication correctness, Phase 3: Reconcile Ramblin' & Amblin' metadata and topics, Phase 4: Improve authoring quality in the site repository, Phase 5: Recording readiness and operator surfaces, Phase 6: Final health, repository hygiene, and delivery

### Community 88 - "During the session"
Cohesion: 0.29
Nodes (7): Challenge against the glossary, Cross-reference with code, Discuss concrete scenarios, During the session, Offer ADRs / Backlog Decisions sparingly, Sharpen fuzzy language, Update CONTEXT.md inline

### Community 89 - "HTML Report Format"
Cohesion: 0.29
Nodes (7): Candidate card, Header, HTML Report Format, Scaffold, Style guidance, Tone, Top recommendation section

### Community 90 - "/ponytail — Reducing Premature Technical Debt"
Cohesion: 0.29
Nodes (6): 1. When to Use This Skill, 2. The Complexity Razor: 5 Interrogations, 3. The Ponytail Ladder, 4. How to Annotate a Seam, 5. Audit Workflow for Agents, /ponytail — Reducing Premature Technical Debt

### Community 93 - "intake_quarantine_service.rb"
Cohesion: 0.43
Nodes (5): corrupt_reason(), notify!(), probe_ok?(), quarantine!(), record!()

### Community 95 - "mp-devtools"
Cohesion: 0.52
Nodes (6): mp-devtools script, cmd_audit(), cmd_config(), cmd_launch(), cmd_test(), show_help()

### Community 96 - "graphify reference: query, path, explain"
Cohesion: 0.33
Nodes (5): For /graphify explain, For /graphify path, graphify reference: query, path, explain, Step 0 — Constrained query expansion (REQUIRED before traversal), Step 1 — Traversal

### Community 97 - "ADR Format"
Cohesion: 0.33
Nodes (6): ADR Format, Numbering, Optional sections, Template, What qualifies, When to offer an ADR

### Community 98 - "Diagram patterns"
Cohesion: 0.33
Nodes (6): Call-graph collapse, Cross-section (good for layered shallowness), Diagram patterns, Hand-built boxes-and-arrows (when Mermaid's layout fights you), Mass diagram (good for "interface as wide as implementation"), Mermaid graph (the workhorse for dependencies / call flow)

### Community 99 - "Process"
Cohesion: 0.33
Nodes (6): 1. Explore, 2. Present candidates as an HTML report, 3. Grilling loop, Glossary, Improve Codebase Architecture, Process

### Community 100 - "Media Pipeline Operator"
Cohesion: 0.33
Nodes (5): Command-Line Operations Suite, Daily YouTube Quota Cooldown Handling, Media Pipeline Operator, Operational Cockpit & URLs, Queue State Machine & Maildir Layout

### Community 101 - "ApplicationController"
Cohesion: 0.33
Nodes (3): ApplicationController, Base, LiveStreamController

### Community 102 - "Types"
Cohesion: 0.33
Nodes (4): Types, Types::BaseInterface, Types, Types::NodeType

### Community 103 - "MediaAssetChunk"
Cohesion: 0.33
Nodes (4): MediaAssetChunk, MediaSearchService, search(), throughput_metrics()

### Community 104 - "cadence_analyzer_service.rb"
Cohesion: 0.53
Nodes (5): analyze_asset(), CadenceAnalyzerService, cohort_summary(), compute_sentiment(), compute_themes()

### Community 105 - "ephemerality_service.rb"
Cohesion: 0.73
Nodes (5): deduplicate_playlist_items!(), evergreen_asset?(), evergreen_video_ids_for(), extract_video_id(), reconcile!()

### Community 107 - "transcript_chunker_service.rb"
Cohesion: 0.60
Nodes (5): chunk(), chunk_plain_text(), chunk_vtt(), parse_seconds(), parse_vtt()

### Community 108 - "caveman/SKILL.md"
Cohesion: 0.40
Nodes (4): Auto-Clarity Exception, Examples, Persistence, Rules

### Community 110 - "Process"
Cohesion: 0.40
Nodes (5): 1. Frame the problem space, 2. Spawn sub-agents, 3. Present and compare, Interface Design, Process

### Community 111 - "Language"
Cohesion: 0.40
Nodes (5): Language, Principles, Rejected framings, Relationships, Terms

### Community 112 - "Panoramic View"
Cohesion: 0.40
Nodes (4): Calibrate before setting targets, Interpret identifiers and outcomes, Panoramic View, Read workflow evidence

### Community 114 - "Mutations::RetryAsset"
Cohesion: 0.40
Nodes (3): Mutations, Mutations::RetryAsset, BaseMutation

### Community 115 - "Mutations::SyncTargets"
Cohesion: 0.40
Nodes (3): Mutations, Mutations::SyncTargets, BaseMutation

### Community 116 - "Mutations::TriggerScan"
Cohesion: 0.40
Nodes (3): Mutations, Mutations::TriggerScan, BaseMutation

### Community 117 - "Mutations::UpdateMediaAsset"
Cohesion: 0.40
Nodes (3): Mutations, Mutations::UpdateMediaAsset, BaseMutation

### Community 118 - "Types::MediaTargetType"
Cohesion: 0.40
Nodes (3): BaseObject, Types, Types::MediaTargetType

### Community 119 - "media_intelligence_service.rb"
Cohesion: 0.90
Nodes (4): ask(), clean_output(), format_timestamp(), summarize_asset()

### Community 122 - "AI Surface & Multi-Agent Integration Guide"
Cohesion: 0.40
Nodes (4): 1. Environment Posture (Home vs. Work), 2. Per-Agent Integration Requirements, 3. Shared Non-Negotiable Rules, AI Surface & Multi-Agent Integration Guide

### Community 123 - "Editorial and companion-publication audit: November 14, 2026"
Cohesion: 0.40
Nodes (4): Applied changes, Editorial and companion-publication audit: November 14, 2026, Evidence and validation, Patreon finding

### Community 124 - "Media Pipeline Feature Migration & Parity Audit Matrix"
Cohesion: 0.40
Nodes (4): 1. Comprehensive Feature Parity Matrix, 2. Key Architectural Enhancements in the New Microservice, 3. Operational Sign-Off & Verification, Media Pipeline Feature Migration & Parity Audit Matrix

### Community 125 - "Pending intake safety"
Cohesion: 0.40
Nodes (4): Discovery, Pending intake safety, Preserved behavior, Verification

### Community 126 - "status_source"
Cohesion: 0.40
Nodes (5): status_source, enum, type, database_direct, http_api

### Community 127 - "post-commit"
Cohesion: 0.40
Nodes (4): post-commit script, GRAPHIFY_CHANGED, GRAPHIFY_REBUILD_LOG, PYTHONHASHSEED

### Community 128 - "mcp.json"
Cohesion: 0.40
Nodes (4): npx, ruby, chrome-devtools, media-pipeline

### Community 129 - "hitl-loop.template.sh"
Cohesion: 0.83
Nodes (3): capture(), hitl-loop.template.sh script, step()

### Community 130 - "graphify reference: add a URL and watch a folder"
Cohesion: 0.50
Nodes (3): For /graphify add, For --watch, graphify reference: add a URL and watch a folder

### Community 131 - "graphify reference: commit hook and native AGENTS.md integration"
Cohesion: 0.50
Nodes (3): For git commit hook, For native AGENTS.md integration, graphify reference: commit hook and native AGENTS.md integration

### Community 132 - "graphify reference: incremental update and cluster-only"
Cohesion: 0.50
Nodes (3): For --cluster-only, For --update (incremental re-extraction), graphify reference: incremental update and cluster-only

### Community 133 - "Media Metadata Curator"
Cohesion: 0.50
Nodes (3): Content Propagation Workflow, Editorial Boundaries & Constraints, Media Metadata Curator

### Community 135 - "Mutations"
Cohesion: 0.50
Nodes (3): Mutations, Mutations::BaseMutation, RelayClassicMutation

### Community 136 - "Resolvers"
Cohesion: 0.50
Nodes (3): Resolvers, Resolvers::BaseResolver, Resolver

### Community 137 - "Types"
Cohesion: 0.50
Nodes (3): Types, Types::BaseArgument, Argument

### Community 138 - "Types"
Cohesion: 0.50
Nodes (3): BaseObject, Types, Types::BaseConnection

### Community 139 - "Types"
Cohesion: 0.50
Nodes (3): BaseObject, Types, Types::BaseEdge

### Community 140 - "Types"
Cohesion: 0.50
Nodes (3): Types, Types::BaseEnum, Enum

### Community 141 - "Types"
Cohesion: 0.50
Nodes (3): Types, Types::BaseField, Field

### Community 142 - "Types"
Cohesion: 0.50
Nodes (3): Types, Types::BaseInputObject, InputObject

### Community 143 - "Types"
Cohesion: 0.50
Nodes (3): Types, Types::BaseObject, Object

### Community 144 - "Types"
Cohesion: 0.50
Nodes (3): Types, Types::BaseScalar, Scalar

### Community 145 - "Types"
Cohesion: 0.50
Nodes (3): Types, Types::BaseUnion, Union

### Community 146 - "Types"
Cohesion: 0.50
Nodes (3): BaseObject, Types, Types::MediaAssetType

### Community 147 - "Types"
Cohesion: 0.50
Nodes (3): BaseObject, Types, Types::MutationType

### Community 148 - "Types"
Cohesion: 0.50
Nodes (3): BaseObject, Types, Types::PipelineStatusType

### Community 149 - "Types"
Cohesion: 0.50
Nodes (3): BaseObject, Types, Types::QueueMetricsType

### Community 155 - "MediaPipeline"
Cohesion: 0.50
Nodes (3): Application, MediaPipeline, MediaPipeline::Application

### Community 156 - "mp-001 - Add-Ruby-4.0-Data.define-and-RBS-4.2-seam-contracts-for-ZtranscribeClient-and-pipeline-stages.md"
Cohesion: 0.50
Nodes (3): Acceptance Criteria, Definition of Done, Description

### Community 157 - "mp-002 - Emit-Rails-C4-components-into-groma-architecture.json.md"
Cohesion: 0.50
Nodes (3): Acceptance Criteria, Definition of Done, Description

### Community 160 - "Issue Tracker: Backlog.md CLI (`backlog`) & Groma.md (`groma`)"
Cohesion: 0.50
Nodes (3): Creating and Managing Tasks, Issue Tracker: Backlog.md CLI (`backlog`) & Groma.md (`groma`), Linking Tasks to Groma Architecture

### Community 161 - "Lifecycle Gap Closure"
Cohesion: 0.50
Nodes (3): Active cancellation implementation, Delivered work, Lifecycle Gap Closure

### Community 162 - "post-checkout"
Cohesion: 0.50
Nodes (3): post-checkout script, GRAPHIFY_REBUILD_LOG, PYTHONHASHSEED

### Community 163 - "pull_request_template.md"
Cohesion: 0.50
Nodes (3): Description, Panoramic View Impact, Quality and Verification Checklist

### Community 169 - "audit_report"
Cohesion: 0.67
Nodes (3): audit_report(), safe_anchored_path?(), validate!()

## Knowledge Gaps
- **579 isolated node(s):** `CadenceAnalyzerService`, `ApplicationHelper`, `RetroactiveEnrichmentService`, `PipelineOperationsService`, `PanoramicSubprocessVerifier` (+574 more)
  These have ≤1 connection - possible missing edges or undocumented components. (Counts symbols only; 1199 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)
- **79 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `MediaAsset` connect `MediaAsset` to `panoramic_trail_service.rb`, `PipelineConfigService`, `site_sync_service.rb`, `MediaStaging`, `DashboardController`, `DailyActivityReportService`, `round_robin_publish_selector_service.rb`, `MediaAssetsController`, `StagingPromotionService`, `ScanIntakeQueuesJob`, `IndexMediaAssetsJob`, `MediaIdentityBackfillService`, `.index`, `MediaTarget`, `pipeline_operations_service.rb`, `PublishDispatchJob`, `PipelineInventoryService`, `Admin::OperationsController`, `.payload`, `ProcessMediaAssetJob`, `media_content_identity_service.rb`, `ValidateSyncStateJob`, `MediaEnrichmentSteps`, `PublishMediaAssetJob`, `index_asset!`, `VideoReconciliationService`, `MediaAssetChunk`, `ephemerality_service.rb`, `GeolocationBackfillService`, `Mutations::RetryAsset`, `Mutations::UpdateMediaAsset`, `.handle_tool_call`?**
  _High betweenness centrality (0.101) - this node is a cross-community bridge._
- **Why does `PipelineConfigService` connect `PipelineConfigService` to `panoramic_trail_service.rb`, `pipeline_config_service.rb`, `pipeline_operations_service.rb`, `site_sync_service.rb`, `MediaStaging`, `DailyActivityReportService`, `youtube_request_logger_service.rb`, `PublishDispatchJob`, `GoogleDriveClient`, `round_robin_publish_selector_service.rb`, `PipelineInventoryService`, `Admin::OperationsController`, `StagingPromotionService`, `ScanIntakeQueuesJob`, `.payload`, `.handle_tool_call`, `.index`, `MediaTarget`?**
  _High betweenness centrality (0.068) - this node is a cross-community bridge._
- **Why does `MediaAssetEvent` connect `panoramic_trail_service.rb` to `PanoramicController`, `.index`, `DailyActivityReportService`?**
  _High betweenness centrality (0.037) - this node is a cross-community bridge._
- **What connects `CadenceAnalyzerService`, `ApplicationHelper`, `RetroactiveEnrichmentService` to the rest of the system?**
  _579 weakly-connected nodes found - possible documentation gaps or missing edges._
- **Should `panoramic_trail_service.rb` be split into smaller, more focused modules?**
  _Cohesion score 0.05109218807848945 - nodes in this community are weakly interconnected._
- **Should `PipelineConfigService` be split into smaller, more focused modules?**
  _Cohesion score 0.06734867860187553 - nodes in this community are weakly interconnected._
- **Should `pipeline_config_service.rb` be split into smaller, more focused modules?**
  _Cohesion score 0.03773584905660377 - nodes in this community are weakly interconnected._