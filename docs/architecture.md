---
title: Media Pipeline Architecture & System Boundaries
slug: architecture
version: 1.0.0
last_updated: "2026-11-15T20:22:36-06:00"
author: Mike Hall
classification: internal_platform_documentation
components:
  rails_app: Rails 8.1.4 (Puma 32000)
  database: PostgreSQL 18 with pgvector (port 5432)
  reverse_proxy: Nginx (media-pipeline.localhost, TLS via mkcert)
  background_worker: Solid Queue (macOS fork safe)
  embeddings_daemon: Metal GPU nomic-embed-text-v2-moe (port 11501, 768-dim)
  conversational_llm: Metal GPU llama-server (port 11500, LLaMA 3.1 8B)
  analytics: Ahoy Sovereign Analytics (/ahoy)
  operations_supervisor: Operations Health Deck (/admin/operations)
  lateral_reference: just3ws.localhost (port 4000/443)
  gem_mirror: gemstash.localhost (port 9292)
  telemetry_collector: otelcol-contrib (port 4318)
  traces: Jaeger (port 16686 / 14318)
  metrics_logs: OpenObserve (port 5080)
---

# Media Pipeline Architecture & System Boundaries

The Media Publication Pipeline is a dedicated background publication service.
It separates video intake, forensic audio DSP, local speech-to-text transcription,
and YouTube Data API publishing from the personal static resume and portfolio site.

## 1. Clean System Boundaries

Previously, the YouTube publishing script ran as an ad-hoc launchd daemon (`com.just3ws.ramblin-pipeline`)
directly inside the Jekyll checkout of `just3ws.github.io`. This created several problems:

- Shell string interpolation caused unescaped space and quote errors when processing filenames.
- Video processing tasks created lock contention and dirty working trees in git.
- Failed uploads had no user interface for inspection, retry, or redress.

The standalone Rails application resolves this by establishing clear boundaries:

- **`media-pipeline`**: Handles state persistence, queue management, retry scheduling, and YouTube API calls.
- **`just3ws.localhost`**: Provides target definitions and receives canonical asset and transcript updates through `SiteSyncService`.
- **Safe Execution**: All calls to `ffmpeg`, `sox`, and `ztranscribe` pass arrays directly to `Open3.capture3`.

## 2. Telemetry and Golden Signals

The application emits OpenTelemetry spans to the local `otelcol-contrib` daemon on port 4318:

- **HTTP Requests**: Traced via `OpenTelemetry::Instrumentation::Rack` and ActionPack.
- **Background Jobs**: Traced via `OpenTelemetry::Instrumentation::ActiveJob` and SolidQueue.
- **Database Queries**: Traced via `OpenTelemetry::Instrumentation::ActiveRecord`, annotated with Marginalia comments.
- **Structured Logging**: Lograge formats request logs as single-line JSON with `trace_id` and `span_id`.

## 3. Storage Hierarchy and Zero Disk Waste

1. **On-Demand Local Ingress (`~/ai/media-pipeline`)**:
   `~/ai/media-pipeline` is a symbolic link to Google Drive's native Apple FileProvider stream (`~/Library/CloudStorage/GoogleDrive-*/My Drive/ai/media-pipeline`).
   Files reside in Google Cloud as `compressed,dataless` stubs consuming 0 bytes of local SSD storage until actively opened.
2. **Google Drive Cloud Archive (`My Drive/ai/media-pipeline`)**:
   Long-term sovereign archive for video masters organized by series and lifecycle stage (`staged/`, `pending/`, `processed/YYYY-MM/`).
   Important Invariant: `/Users/mike/ai` must never be registered in Google Drive "Folders from your computer" (`My Mac`), as that subsystem forces full local downloads instead of on-demand streaming.
3. **Local Scratch Working Buffer (`tmp/staging/`)**:
   An `NSFileCoordinator` read triggers on-demand materialization for active cloud sources, then the completed master is atomically copied into fast local NVMe scratch storage. Audio extraction (16kHz WAV mono) and Whisper Metal STT run from this local buffer.
4. **Automatic Master Release**:
   When an asset is successfully uploaded to YouTube and verified in Google Drive, local scratch buffers are scrubbed. Moving the archive file does not establish that its local data has been evicted; verify `dataless` residency before claiming SSD space was reclaimed.

## 4. Publication contracts

`MediaPublicationContract` validates transcript presence, upload metadata, and
the upload response before those values authorize the next publication step.
`PostPublishResult` distinguishes staged drafts, failed hooks, and skipped
hooks. Configured structured series can stage local Patreon companion drafts;
Ramblin' & Amblin' gets a monthly digest of public YouTube activity. Both paths
await manual publication, and no remote Patreon post is claimed.

`EditorialReview` records the operator's publication decision and quality,
consent, rights, sensitive-content, and metadata checks. New assets cannot enter
the publisher until that record clears. `evergreen_candidate` records editorial
intent before upload; `evergreen_requested` records desired state, and
`evergreen` records the last confirmed YouTube and playlist state.

The pure Ruby value interfaces have RBS signatures and runtime signature tests
through `bin/mp-typecheck`. They supplement the Rails job integration tests;
they do not replace state transition guards, database constraints, or recovery
of partially completed external operations.

See [the implementation scope](plans/publication-contracts.md) and
[the public-readiness assessment](public-readiness-2026-11-14.md).

## Architecture maps

Use the [system map](architecture/system-map.md) for the C4 boundary, HTTP
surface, queue and schedule wiring, integration ownership, and analysis-tool
coverage. Use the [workflow map](workflow-map.md) for the end-to-end asset
lifecycle and sequence. These maps complement the interactive Panoramic views;
the system map is the curated source for relationships that static symbol
analysis cannot establish.
