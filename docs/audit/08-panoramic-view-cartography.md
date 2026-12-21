# 08. Panoramic View 4D Cartography, 3-Account Reconciliation, and Surface Map

This chapter applies the **Panoramic View 4D System Mapping Methodology** across Longitudinal, Latitudinal, Context (Three-Account Reconciliation), and Temporal/Impact axes, and maps the complete MCP, CLI, and OpenAPI surface of `media-pipeline`.

## 1. Longitudinal Axis (Actor Journey Across)

| Stage | Actor / Ingress | UI / API / CLI Horizon | Controller / Job / Service | State Machine Event & Exit State |
| :--- | :--- | :--- | :--- | :--- |
| 1. Intake | Operator / Drive drop | `POST /operations/enqueue_staged` or `bin/mp scan` | `OperationsController#enqueue_staged` (`app/controllers/operations_controller.rb:114`) -> `ScanIntakeQueuesJob` | `staged` -> `pending` (`queue_for_ingest`) |
| 2. Hydration | Solid Queue (`media_hydrate`) | `HydrateMediaAssetJob` (`app/jobs/hydrate_media_asset_job.rb:10`) | `MediaStaging` concern + `media_pipeline_coordinated_copy.swift` | `pending` -> `hydrating` -> `pending` (`begin_hydration` / `finish_hydration`) |
| 3. Enrichment | Solid Queue (`media_processing`) | `EnrichMediaAssetJob` | `MediaEnrichmentSteps`, `ztranscribe`, `VideoAutoGradeService`, `EmbeddingService` | `pending` -> `enriching` -> `enriched` (`begin_enrich` / `finish_enrich`) |
| 4. Governance Gate | Operator / Policy | `POST /media_assets/:id/complete_editorial_review` or `bin/mp review clear` | `MediaAssetsController#complete_editorial_review` (`app/controllers/media_assets_controller.rb:127`) | `blocked` -> `enriched` / `publishing` |
| 5. Publication | Solid Queue (`media_publish`) | `PublishDispatchJob` -> `PublishMediaAssetJob` (`app/jobs/publish_media_asset_job.rb:8`) | `RoundRobinPublishSelectorService`, `PublicationGuardService`, `YoutubeClient` | `enriched` -> `publishing` -> `uploaded` -> `processed` (`complete`) |
| 6. Closeout | Post-publish hook / Datalake | `GET /live/stream`, `GET /api/datalake`, `bin/mp drive evict` | `GoogleDriveWorkspaceService`, `YoutubeDatalakeSyncJob`, `LiveStreamController#stream` | `PanoramicRun`: `running` -> `completed` |

## 2. Latitudinal Axis (Request-Response Waves Down and Back)

1. **Wave 1 (Cockpit & API Request):** Browser/CLI -> Nginx `:443` (`/opt/homebrew/etc/nginx/servers/media-pipeline.conf:17-33`, TLS 1.3) -> Puma `127.0.0.1:32000` (`config/puma.rb:32`) -> Rack stack (`HostAuthorization`, `RequestId`, `Cookies`, `Session`, `CSP`, `Bullet::Rack`) -> Controller + Strong Parameters -> Domain Service -> PostgreSQL `18.7` (`pool: 16`) -> HTML/JSON/SSE upward response with `traceparent` meta tag (`app/views/layouts/application.html.erb:53-54`).
2. **Wave 2 (Async Queue Dispatch):** Controller/CLI enqueues ActiveJob -> `solid_queue_jobs` (`media_pipeline_development_queue`) -> Solid Queue Worker (`config/queue.yml:6-13`) -> `SolidQueueOtel.enrich_current_span` (`config/initializers/solid_queue_otel.rb:9-18`) -> Domain lane (`Hydrate`/`Enrich`/`Publish`) -> External APIs (YouTube Data API v3, Google Drive API, `llama-server:11500`) -> `MediaAssetEvent` + `PanoramicObservation` persisted -> SSE `/live/stream` pushes updated snapshot upward to Cockpit.
3. **Wave 3 (MCP & CLI Inquiry):** AI Agent / Operator -> `bin/mcp_server.rb` (stdio JSON-RPC) or `bin/mp-inquire` -> `PipelineInquiryService` (read-only) -> PostgreSQL primary + `config/pipeline_stages.yml` -> structured JSON/TSV response (`0` YouTube API units for datalake queries).

## 3. Context Axis (Three-Account Reconciliation & Delta Inventory)

| Area | Account 1: Docs / Specs Claim | Account 2: Implemented Domain Model | Account 3: Observed Runtime Behavior | Delta Status |
| :--- | :--- | :--- | :--- | :--- |
| Lograge Format | `README.md:28` previously listed `Lograge JSON` | `config/application.rb:59` sets `Lograge::Formatters::LTSV.new` | Runtime logs emit LTSV (`type=request`, `trace_id=...`, `span_id=...`) | **DELTA-01 (Resolved in README)** |
| WebSockets / Solid Cable | `README.md:26` listed `Solid Cable`; Nginx configures `/cable` (`media-pipeline.conf:49`) | `Gemfile` omits `solid_cable`; `config/application.rb:4-8` omits `action_cable/railtie` | Live updates run over SSE (`GET /live/stream`), not ActionCable | **DELTA-02 (Documented & README aligned)** |
| OpenAPI Route Coverage | `docs/openapi.yaml` updated with all 11 previously undocumented API endpoints (`/api/datalake`, `/api/drift`, `/api/plan`, `/api/taxonomy`, `/api/youtube_requests`, `/api/reports*`, `/api/timeline`, `/api/palette`, `/ztranscribe/api/v1/*`) | `config/routes.rb` + `Ztranscribe::Engine` routes | Live endpoints return `200 OK` via Nginx | **DELTA-03 (Fixed Forward)** |
| `media_assets.status` Indexing | Fast queue queries across status lanes | Added composite B-tree index `index_media_assets_on_status_and_updated_at` (`db/migrate/20261214233500_add_audit_query_indexes.rb`) | Eliminates `2,217,418` seq-scan hotspot on `WHERE status = $1 ORDER BY updated_at` | **DELTA-04 (Fixed Forward)** |
| `media_asset_events.event_type` Indexing | Event filtering by type | Added B-tree index `index_media_asset_events_on_event_type` (`db/migrate/20261214233500_add_audit_query_indexes.rb`) | Eliminates `24.43ms` mean seq scan on `WHERE event_type = $1` | **DELTA-05 (Fixed Forward)** |
| PostgreSQL OTel Hook | `opentelemetry-instrumentation-all` in `Gemfile:73` | `config/initializers/opentelemetry.rb:34` explicitly disables `OpenTelemetry::Instrumentation::PG` (Ruby 4.0 / arm64 segfault guard) | ActiveRecord instrumentation provides SQL spans safely without PG C-ext hook | **Aligned (Intentional Guard)** |
| `MediaAsset` AASM States | `docs/enrich-publish-partition-specification.md` & `docs/diagrams/` | `app/models/media_asset.rb:77-139` defines 13 states + 12 events | Z3 `fsm_termination.smt2` proves `unsat` for duplicate fresh publish | **Aligned (`delta = 0`)** |

## 4. Temporal and Impact Axis (Decision Assets and Blast Radius)

| Decision Asset | Canonical Code Path | Backing Tables / Files | Blast Radius |
| :--- | :--- | :--- | :--- |
| Editorial & Title Release Policy | `app/models/editorial_review.rb:6-16`, `app/services/publication_guard_service.rb` | `editorial_reviews` (5 PG `CHECK` constraints), `media_assets.editorial_review_required` | **High** (gates all public YouTube uploads) |
| YouTube Daily Quota Budget (`10,000u`) | `app/services/youtube_quota_service.rb`, `app/jobs/publish_dispatch_job.rb` | `log/youtube_requests.jsonl`, `Rails.cache`, `media_assets.status` | **High** (defers publish lane until 02:00 CT reset) |
| Single-Source Config (`PipelineConfigService`) | `app/services/pipeline_config_service.rb`, `config/pipeline_stages.yml` | All 146 services + `bin/mp-lint:97-112` Gate 12 drift check | **Global** (paths, ports, binaries, dry-run) |
| FileProvider Cloud Residency & Eviction | `app/services/google_drive_workspace_service.rb:990-997`, `app/jobs/concerns/media_staging.rb` | `~/ai/media-pipeline/just3ws-mike/` (APFS dataless files) | **Medium** (local NVMe usage & hydration latency) |
| Episode Autonomous Cycle Hold Policy | `app/services/episode_workbench_service.rb:57-71`, `app/services/episode_daily_cycle_store.rb` | `storage/episode-daily-cycles/*.json` | **Low / Isolated** (`ramblin-amblin` only) |

## 5. Complete MCP, CLI, and OpenAPI Surface Map

### MCP Stdio Server (`bin/mcp_server.rb`, `mcp.json`, `.agents/mcp_config.json`)

- **Transport:** JSON-RPC over stdio (`bin/mp mcp`).
- **Tools (18):** `media_pipeline_status`, `media_pipeline_list_assets`, `media_pipeline_inspect_asset`, `media_pipeline_search_transcripts`, `media_pipeline_timeline`, `media_pipeline_youtube_inquiry`, `media_pipeline_datalake`, `media_pipeline_drift`, `media_pipeline_publish_plan`, `media_pipeline_playlist_taxonomy`, `media_pipeline_query_queues`, `media_pipeline_blockages`, `media_pipeline_errors`, `media_pipeline_targets`, `media_pipeline_reports`, `media_pipeline_health`, `media_pipeline_capabilities`, `media_pipeline_read_context_doc`, plus write actions `media_pipeline_trigger_scan`, `media_pipeline_retry_asset`.
- **Discovery Manifest:** `GET /api/capabilities`, `GET /.well-known/media-pipeline-capabilities.json`, and `bin/mp capabilities --json` (29 KB machine-readable contract covering `cli_commands`, `mcp_tools`, `mcp_resources`, `mcp_prompts`, `stages`, `swimlanes`, `context_docs`).

### OpenAPI 3.1 Specification (`docs/openapi.yaml`)

Documented paths in `docs/openapi.yaml`:

- `GET /api/capabilities` (`docs/openapi.yaml:14`)
- `GET /.well-known/media-pipeline-capabilities.json` (`docs/openapi.yaml:52`)
- `GET /api/status` (`docs/openapi.yaml:65`)
- `GET /live/stream` (`docs/openapi.yaml:78`)
- `POST /operations/scan` (`docs/openapi.yaml:91`)
- `POST /operations/sync_targets` (`docs/openapi.yaml:111`)
- `POST /operations/pause` (`docs/openapi.yaml:131`)
- `POST /operations/resume` (`docs/openapi.yaml:148`)
- `POST /operations/requeue/{id}` (`docs/openapi.yaml:165`)
- `GET /api/search` (`docs/openapi.yaml:188`)
- `POST /api/ask` (`docs/openapi.yaml:221`)
- `GET /admin/operations` (`docs/openapi.yaml:254`)
- `GET /ahoy` (`docs/openapi.yaml:267`)
- `POST /media_assets/{id}/set_privacy` (`docs/openapi.yaml:280`)

Undocumented live API routes flagged in Delta Inventory (DELTA-03): `GET /api/datalake`, `GET /api/drift`, `GET /api/plan`, `GET /api/taxonomy`, `GET /api/youtube_requests`, `GET /api/reports`, `GET /api/reports/compare`, `GET /api/reports/:date`, `GET /api/timeline`, `GET /api/palette`, `POST /graphql`, `GET /_docs/*`, and `GET /ztranscribe/api/v1/transcriptions/source/:source_id`.

## 6. Live Audit of `/panoramic`, `/panoramic/ztranscribe`, and `Ztranscribe::Engine`

Live verification on `2026-12-14` confirmed all seven Panoramic and Ztranscribe endpoints return `HTTP 200` via Nginx (`https://media-pipeline.localhost/panoramic`, `/panoramic/ztranscribe`, `/panoramic/ztranscribe/diagram.svg`, `/panoramic/diagram.svg`, `/panoramic/atlas`, `/panoramic/flow.bpmn`, `/ztranscribe`).

### Registered Flows and Live Run Counts (`PanoramicFlowRegistry` & `PanoramicRun`)

| Flow ID | Workflow ID | Stages / Nodes | Live `PanoramicRun` Breakdown |
| :--- | :--- | :--- | :--- |
| `media-publication.v1` | `media-publication` | `6` / `13` | `35 running` (legacy), `18 failed`, `4 completed`, `3 canceled` |
| `media-publication.v2` | `media-publication` | `6` / `17` | `3 canceled` |
| `media-publication.v3` | `media-publication` | `6` / `22` | `446` operational runs (`377 failed`, `25 canceled`, `19 completed`, `15 duplicate`, `6 running`, `4 held`) |
| `ztranscribe.v1` | `media-transcription` | `4` / `19` | `0` rows in PostgreSQL `panoramic_runs` |

### `Ztranscribe::Engine` & Subsystem Health (`ztranscribe.doctor.v1`, `0936026.M3`)

- **Engine Persistence (`engines/ztranscribe/app/models/ztranscribe/`):** `317` `MediaSource`, `2,422` `PipelineRun`, `1,664` `Job`, `73` `KnownTerm`, `368` `Lesson` records active in `Ztranscribe::Record`.
- **Healthy Layers:** Apple Silicon Metal GPU (`:ok`), binaries (`whisper-cli`, `ztranscribe`, `ffmpeg-full`, `ffprobe` `:ok`), weights (`ggml-large-v3-turbo.bin`, `1536.0 MB` `:ok`), Pyannote diarization (`:ok`).
- **Degraded Layers (`status: :degraded`):** `context_engine` (`http://127.0.0.1:7010/health`) returns `Connection refused` (explaining `zdots-brain` canonical transcription enqueue errors), and `telemetry` reports `5` transcription error signals in the last `24h` (`status: :intermittent_failure`).

### Additional Deltas Discovered (`DELTA-06` through `DELTA-09`)

- **DELTA-06 (Zero `ztranscribe.v1` Runs in PG `panoramic_runs`):** `/panoramic/ztranscribe` (`app/controllers/panoramic_controller.rb:47-58`) reports `0` calibration runs because `Ztranscribe::PipelineRun` (`2,422` rows) writes to the engine's backing store rather than emitting `PanoramicRun` rows with `flow_id: "ztranscribe.v1"`.
- **DELTA-07 (Context Engine Port `7010` Unreachable):** `ZtranscribeSubsystemHealthService.check` reports `127.0.0.1:7010` connection refused, degrading Path B canonical distillation.
- **DELTA-08 (Whisper Model Name Drift - Fixed Forward):** Updated `config/panoramic_flows/ztranscribe.v1.yml:79` to `whisper-cli / ggml-large-v3-turbo` to match `ztranscribe.doctor.v1` (`ggml-large-v3-turbo.bin`).
- **DELTA-09 (Zero `PanoramicSloEvaluation` Rows & Legacy v1 `running` Runs):** `PanoramicSloEvaluation.count == 0` on `/panoramic` (`app/controllers/panoramic_controller.rb:15`), and `35` historical `media-publication.v1` runs remain in `running` state.

## 7. Cross-Cutting Entry, Exit, and Error Evidence (2026-12-16)

The preceding live snapshot is historical evidence from December 14, 2026; it
must not be read as the current service state. The Panoramic implementation
audit identified these design gaps and addressed them in the current code:

1. `PanoramicRun` is the canonical run index. `PanoramicRunQueryService` and
   `/panoramic/:run_id` load normalized observations for asset-backed and
   standalone subprocess runs. A child run no longer requires a
   `MediaAssetEvent` merely to be visible.
2. `pipeline_error_occurrences` is append-only at the ActiveRecord and
   PostgreSQL layers. Its aggregate, media asset, and Panoramic run references
   restrict parent deletion. HTTP boundary URIs have credentials removed and
   query data discarded; unsafe userinfo and local file paths are rejected.
3. `/panoramic` reports declared job, HTTP, GraphQL, MCP, CLI, scheduled,
   subprocess, and file boundaries alongside per-flow run and durable
   `PanoramicBoundaryEvent` counts.
   Runtime states distinguish `observed`, `observed_zero`,
   `mapped_but_unobserved`, and `unavailable`. The current census is explicit
   that catalog declarations are not proof of instrumentation execution.
4. The graph API reports flow evidence and distinguishes completed, failed,
   held, canceled, interrupted, duplicate, and unavailable run evidence.
5. Surface ingress and egress/error writes are paired. A missing terminal
   boundary is visible as an unclosed interaction. The census preserves total
   unclosed counts and separates pairs attached to terminal runs from pairs
   still live or lacking run evidence. Terminal-run orphans remain visible as
   historical interruption evidence; they do not count as live conformance
   failures. Start and checkpoint writes are atomic; a required persistence failure raises
   `EvidencePersistenceError` rather than silently treating the business path
   as proven.

## 8. Operator CLI and Run Attribution Follow-Up (2026-12-17)

The first repository-local read-only CLI inspection exposed two gaps. The
`runs` command attempted to format `PanoramicRun` rows as event objects, which
raised because runs do not have `details`; it now emits canonical run fields,
including surface flow and ingress boundary. Run creation now resolves
`surface_flow_id` from the selected registered flow before consulting the
ambient pillar, so root media-publication runs are attributed even when no
caller explicitly passes a flow ID. Transcription-created runs use the same
catalog attribution rule. Existing rows with a null surface flow remain
historical evidence and are not rewritten. The panoramic-view operator skill
also falls back to the repository's `bin/mp` launcher when a global `mp` is not
installed.

Use [`panoramic-flow-and-phalanx-duel-runbook.md`](../panoramic-flow-and-phalanx-duel-runbook.md)
for the full 18-flow entrypoint, codepoint, exit, hold, and error inventory,
the matrix interpretation, evidence paths, and next-batch Phalanx Duel release
procedure. The live matrix is preferable to copied sample counts because
observations and external service state change over time.

## 9. Transcript Confidence and Profanity Gates (2026-12-17)

The media-publication DAG now declares transcript profanity detection,
confidence threshold, operator confirmation, and upload-copy bleep as explicit
Panoramic tasks and gates. Runs record candidate counts and bounded reason
codes at each seam; failures to render a configured bleep terminate through a
dedicated error gate. The transcription profile is configured as
`max-accuracy`, and ztranscribe's `--json-full` token confidence and timestamps
are retained only for matching profanity words. High-confidence configured
F-words are automatically bleeped at token boundaries; low-confidence and
legacy VTT-only matches pause for a reviewer to confirm or reject and edit
start/stop times. The public source and canonical transcript remain unchanged.

## 10. Publication Substeps and Resumable Upload Evidence (2026-12-21)

A long YouTube upload previously appeared as one broad `publication.execute`
interval. The v3 flow and `PublishMediaAssetJob` now expose audio conditioning,
profanity render, resumable upload, caption sync, playlist sync, and archive
mirror as distinct ingress/egress/error checkpoints. YouTube's acknowledged
resumable byte range is reported at bounded 5 percent milestones. Observations
contain confirmed bytes, total bytes, percentage, and a safe component status;
they omit the resumable session URL, credentials, and media content.

Treat `upload_acknowledged` as evidence that the upload endpoint accepted the
video object. Public visibility is a separate later observation, and captions,
playlist membership, archive closeout, canonical enqueue, and catalog sync can
still succeed or fail independently. This makes a stalled publication
inspectable without conflating a completed upload with the business outcome.
