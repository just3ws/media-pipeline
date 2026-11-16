---
title: Media Pipeline System Map
slug: architecture-system-map
version: 1.0.0
last_updated: "2026-11-15"
---

# Media Pipeline System Map

This is the source-grounded C4 and runtime map for the local media-pipeline
system. It records runtime relationships that a symbol graph cannot infer from
Ruby calls alone. The detailed asset-state transitions and publication sequence
remain in the [workflow map](../workflow-map.md); the database model is in the
[ERD](../erd.md).

## System context

The operator uses the local cockpit or `bin/mp` to curate recordings, inspect
pipeline state, and resolve publication decisions. The local TLS Nginx entry
point forwards to the Rails/Puma service on loopback port 32000; the operator
CLI loads the same Rails application directly. The Rails application owns the
lifecycle state and coordinates local tools and outside services. Original
media remains in Google Drive; verified working copies are staged locally while
processing. See the [local service boundary](../owners-manual.md#launchd-services-ports-and-urls)
and [`config/puma.rb`](../../config/puma.rb).

```mermaid
flowchart LR
  Operator["Operator"] -->|HTTPS cockpit| Proxy["Local Nginx"]
  subgraph System["Media Pipeline system"]
    CLI["bin/mp CLI"]
    Rails["Rails application\nPuma, controllers, Active Job"]
    Queue["Solid Queue\nrecurring scheduler and workers"]
    Postgres[("PostgreSQL\napplication and Solid Queue")]
    Scratch[("Local staging\ntmp/staging")]
  end
  Operator -->|local commands| CLI
  Proxy -->|HTTP loopback :32000| Rails
  CLI -->|Rails services and jobs| Rails

  Rails -->|state and queue records| Postgres
  Rails -->|enqueue and execute| Queue
  Queue --> Rails

  Drive["Google Drive\nApple File Provider"] -->|coordinated source reads| Rails
  Rails -->|verified temporary working copies| Scratch
  Rails -->|ffprobe, ffmpeg, ztranscribe| MediaTools["Local media tools"]
  Rails -->|title and transcript analysis| LocalModels["On-device model endpoints\nApfel and local chat model"]
  Rails <-->|embedding vectors| Embedder["Local embedding endpoint\nOpenAI-compatible API"]
  Rails -->|video, captions, playlists| YouTube["YouTube Data API"]
  Rails -->|manifest and transcript sync| Site["just3ws.github.io\ncanonical content site"]
  Rails -->|OTLP traces| Telemetry["OpenTelemetry collector\nand Jaeger"]
  Rails -->|writes companion drafts| Drafts[("Local Patreon draft files")]
  Operator -->|manual publication| Patreon["Patreon"]
```

There is no Rails-to-Patreon connection. For configured series, the pipeline
writes companion drafts locally; Ramblin' & Amblin' activity is summarized in a
monthly digest draft. The operator reviews and publishes those drafts manually.

## Application responsibilities

| Responsibility | Runtime owners | Evidence |
| --- | --- | --- |
| HTTP and operator control | Dashboard, media-asset, operations, API, and Panoramic controllers | [`config/routes.rb`](../../config/routes.rb), [`app/controllers/`](../../app/controllers/) |
| Pending intake and staged promotion | `ScanIntakeQueuesJob`, `StagingPromotionService`, `PipelineClassifierService` | [`app/jobs/scan_intake_queues_job.rb`](../../app/jobs/scan_intake_queues_job.rb), [`app/services/staging_promotion_service.rb`](../../app/services/staging_promotion_service.rb), [`app/services/pipeline_classifier_service.rb`](../../app/services/pipeline_classifier_service.rb) |
| Source hydration and verification | `HydrateMediaAssetJob`, `MediaStaging`, File Provider coordination, `ffprobe` | [`app/jobs/hydrate_media_asset_job.rb`](../../app/jobs/hydrate_media_asset_job.rb), [`app/jobs/concerns/media_staging.rb`](../../app/jobs/concerns/media_staging.rb) |
| Transcription and enrichment | `EnrichMediaAssetJob`, `MediaEnrichmentSteps`, `ztranscribe`, metadata and title curation | [`app/jobs/enrich_media_asset_job.rb`](../../app/jobs/enrich_media_asset_job.rb), [`app/jobs/concerns/media_enrichment_steps.rb`](../../app/jobs/concerns/media_enrichment_steps.rb), [`app/services/video_title_curation_service.rb`](../../app/services/video_title_curation_service.rb) |
| Transcript indexing and retrieval | `AssetVectorIndexService`, `EmbeddingService`, `MediaSearchService`, PostgreSQL lexical and vector search | [`app/services/asset_vector_index_service.rb`](../../app/services/asset_vector_index_service.rb), [`app/services/embedding_service.rb`](../../app/services/embedding_service.rb), [`app/services/media_search_service.rb`](../../app/services/media_search_service.rb), [`app/jobs/index_media_assets_job.rb`](../../app/jobs/index_media_assets_job.rb) |
| Editorial and state invariants | `MediaAsset`, `EditorialReview`, publication value contracts | [`app/models/media_asset.rb`](../../app/models/media_asset.rb), [`app/models/editorial_review.rb`](../../app/models/editorial_review.rb), [`app/services/media_publication_contract.rb`](../../app/services/media_publication_contract.rb) |
| Quota-aware publication selection | `PublishDispatchJob`, round-robin FIFO selector, quota ledger | [`app/jobs/publish_dispatch_job.rb`](../../app/jobs/publish_dispatch_job.rb), [`app/services/round_robin_publish_selector_service.rb`](../../app/services/round_robin_publish_selector_service.rb), [`app/services/youtube_quota_service.rb`](../../app/services/youtube_quota_service.rb) |
| Upload and finalization | `PublishMediaAssetJob`, `YoutubeClient`, `SiteSyncService`, archive verification | [`app/jobs/publish_media_asset_job.rb`](../../app/jobs/publish_media_asset_job.rb), [`app/services/youtube_client.rb`](../../app/services/youtube_client.rb), [`app/services/site_sync_service.rb`](../../app/services/site_sync_service.rb) |
| Recovery and operations | `PipelineOperationsService`, recovery/reconciliation services, service doctor | [`app/services/pipeline_operations_service.rb`](../../app/services/pipeline_operations_service.rb), [`app/services/media_recovery_service.rb`](../../app/services/media_recovery_service.rb), [`bin/mp-service`](../../bin/mp-service) |
| Trace and workflow evidence | `PanoramicTrailService`, flow registry, OpenTelemetry instrumentation | [`app/services/panoramic_trail_service.rb`](../../app/services/panoramic_trail_service.rb), [`app/services/panoramic_flow_registry.rb`](../../app/services/panoramic_flow_registry.rb), [`config/initializers/solid_queue_otel.rb`](../../config/initializers/solid_queue_otel.rb) |

## HTTP surface

The Rails router is the authoritative mapping from HTTP entry points to
controllers. These route families represent distinct operator tasks:

| Route family | Responsibility | Source |
| --- | --- | --- |
| `/` and `/live/stream` | Cockpit and live queue updates | [`config/routes.rb`](../../config/routes.rb), [`DashboardController`](../../app/controllers/dashboard_controller.rb), [`LiveStreamController`](../../app/controllers/live_stream_controller.rb) |
| `/media_assets` | Asset review, metadata, privacy, recovery, and editorial decisions | [`config/routes.rb`](../../config/routes.rb), [`MediaAssetsController`](../../app/controllers/media_assets_controller.rb) |
| `/operations` and `/admin/operations` | Intake scans, pause/resume, recovery actions, and service operations | [`config/routes.rb`](../../config/routes.rb), [`OperationsController`](../../app/controllers/operations_controller.rb), [`Admin::OperationsController`](../../app/controllers/admin/operations_controller.rb) |
| `/api/*` | Status, reports, YouTube request telemetry, search, and assistant queries | [`config/routes.rb`](../../config/routes.rb), [`ApiController`](../../app/controllers/api_controller.rb), [`IntelligenceController`](../../app/controllers/intelligence_controller.rb) |
| `/panoramic/*` | Run evidence, workflow diagrams, comparisons, and ztranscribe subprocess view | [`config/routes.rb`](../../config/routes.rb), [`PanoramicController`](../../app/controllers/panoramic_controller.rb) |
| `/jobs` | Solid Queue jobs, queues, workers, and recurring-task inspection | [`config/routes.rb`](../../config/routes.rb), Mission Control Jobs engine |
| `/graphql` | GraphQL execution endpoint | [`config/routes.rb`](../../config/routes.rb), `GraphqlController` |
| `/ahoy` | Local visit and event analytics cockpit | [`config/routes.rb`](../../config/routes.rb), `AhoyDashboardController` |

PgHero and GraphiQL are mounted only in development/test or development,
respectively. These environment-gated mounts are visible in the router and are
not production service boundaries.

## Queue and recurring execution

Solid Queue runs four media lanes with a strict global one-asset work-in-flight
policy. Queue names and worker subscriptions are configured in
[`config/queue.yml`](../../config/queue.yml). The intake and dispatch jobs use
the default lane; hydration, enrichment, and publication use their dedicated
lanes.

| Trigger | Schedule | Runtime owner |
| --- | --- | --- |
| Intake scan | Every 1 minute in development; every 2 minutes in production | `ScanIntakeQueuesJob` |
| Publish dispatch | Every 2 minutes | `PublishDispatchJob` |
| Ephemerality reconciliation | Every 6 hours | `EphemeralitySweepJob` |
| Database backup | Daily at 3 AM Chicago time | `DatabaseBackupService.perform` |
| Ahoy retention | Daily at 4 AM | `AhoyRetentionJob` |
| Daily activity report | Daily at 6 AM | `DailyActivityReportJob` |
| Panoramic SLO evaluation | Every 5 minutes | `PanoramicSloEvaluationJob` |
| Patreon activity digest | Monthly at 8 AM Chicago time | `PatreonActivityDigestJob` |

The schedule is declared in [`config/recurring.yml`](../../config/recurring.yml);
Solid Queue's wall-clock timezone is set in
[`config/application.rb`](../../config/application.rb). Job-to-job handoffs
are source calls, not just schedule declarations: intake enqueues hydration,
hydration enqueues enrichment, enrichment may enqueue publication dispatch,
and dispatch selects and enqueues one eligible publish job. See the linked job
owners above and the [workflow sequence](../workflow-map.md#runtime-sequence).

## Data and integration boundaries

- **PostgreSQL** stores targets, media assets, editorial decisions, lifecycle
  events, Panoramic runs and observations, reports, searchable transcript
  chunks and vectors, and Solid Queue state. The authoritative relationships
  and columns are in [`docs/erd.md`](../erd.md) and the current schema.
- **Google Drive File Provider** is the durable source and archive. Hydration
  requests a coordinated read before creating a verified local working copy.
  The application does not own Drive's internal storage implementation.
- **Local staging** is temporary working space for verification, audio
  extraction, transcription, and upload. It is released by lane cleanup and
  publication archival rules; it is not the durable source of truth.
- **Local media tools** include `ffprobe`, `ffmpeg-full`, and `ztranscribe`.
  The Rails job invokes these through subprocess boundaries and validates
  outputs before advancing publication state.
- **Local chat models** support title curation and transcript analysis. Title
  curation tries the on-device Apfel endpoint first, then the configured local
  chat endpoint; transcript Q&A and summaries use the configured local model.
  These model calls do not require the optional gateway. See
  [`app/services/video_title_curation_service.rb`](../../app/services/video_title_curation_service.rb),
  [`app/services/media_intelligence_service.rb`](../../app/services/media_intelligence_service.rb),
  and [`config/pipeline_stages.yml`](../../config/pipeline_stages.yml).
- **Local embedding endpoint** uses an OpenAI-compatible API on the configured
  loopback endpoint (default port 11501). Enrichment calls
  `AssetVectorIndexService` to chunk transcript text, generate embeddings, and
  persist them with PostgreSQL/pgvector. Search combines PostgreSQL lexical
  results with cosine-nearest vector results using reciprocal-rank fusion.
  Indexing is fail-soft during enrichment; `IndexMediaAssetsJob` supports
  explicit indexing and backfill. See [`config/pipeline_stages.yml`](../../config/pipeline_stages.yml),
  [`app/jobs/enrich_media_asset_job.rb`](../../app/jobs/enrich_media_asset_job.rb),
  and [`app/models/media_asset_chunk.rb`](../../app/models/media_asset_chunk.rb).
- **YouTube Data API** is the remote publication system. Upload sessions,
  captions, playlist membership, quota use, and post-upload reconciliation are
  coordinated by the publication jobs and `YoutubeClient`.
- **Canonical site** receives validated public metadata and transcript files
  through `SiteSyncService`; it does not own pipeline state.
- **Context Engine** may receive canonical transcript data through
  `CanonicalTranscriptionEnqueueService`. This is a downstream knowledge
  integration and is not required to complete YouTube publication.
- **Patreon** is a manual-publication boundary. The pipeline can prepare local
  companion drafts and activity digests; it does not claim remote publication.
- **Telemetry** receives local OpenTelemetry traces. Panoramic records provide
  durable stage/run evidence in PostgreSQL; traces are diagnostic signals, not
  the asset lifecycle source of truth.

## Mapping coverage and limits

Graphify structurally indexes Ruby source and is useful for navigating classes,
methods, and direct call evidence. It does not, by itself, provide a complete
Rails runtime map: route dispatch, YAML-defined recurring schedules and worker
subscriptions, process launch configuration, File Provider behavior, and
remote side effects require source/configuration review and runtime evidence.
Treat inferred or weakly connected graph edges as navigation hints.

Groma currently has the official JavaScript scanner selected for this
repository, so its source-backed map covers browser JavaScript only. Its
[official language list](https://github.com/MrLesk/groma.md#which-languages-does-it-support)
does not include Ruby. The Rails architecture is therefore documented here and
in the workflow map rather than represented as hand-authored Groma components
with unsupported code ownership. Revisit that boundary if an official Ruby
scanner becomes available.
