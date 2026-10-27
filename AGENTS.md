<!-- ═══════════════════════════════════════════════════════════════════════
     CURRENT FOCUS - last updated 2026-10-27
     Cold-start resume state, canonical for every agent tool. Whoever closes
     a session rewrites this block in place - step one, before the wrap-up.
     Backlog + git log are truth for exact task status / SHAs; if this block
     contradicts them, trust them and fix the block.

     THIS REPO IS PUBLIC. This block is committed and world-readable - keep
     it to "what content/feature is being built". Anything about employment
     status, targeting, or career narrative goes ONLY in the local deep
     handoff, never here.

       In flight:
       - CLEAN SWITCHOVER & STORAGE CONSOLIDATION (2026-10-27):
         Consolidated all media pipeline operations under the standalone Rails 8 microservice (`media-pipeline.localhost:32000`) and retired the legacy `My Drive/media-pipeline` directory tree:
         - Consolidated Cloud Roots:
           - All 82 files from `My Drive/media-pipeline` moved into `My Drive/ai/media-pipeline` with 0 collisions.
           - Updated database records and deleted legacy directory.
           - `PipelineConfigService` strictly monitors `~/ai/media-pipeline` and `~/Library/CloudStorage/GoogleDrive-*/My Drive/ai/media-pipeline`.
         - Two-Lane Decoupled Architecture:
           - Lane 1: Local Metal GPU Whisper STT, audio DSP, and metadata synthesis (`EnrichMediaAssetJob`, quota-free, 0 local SSD bytes left behind).
           - Lane 2: Quota-gated YouTube resumable upload, captions upload, and playlist insert (`PublishMediaAssetJob`, supervised by `PublishDispatchJob` with 2,050 units floor).
         - Inventory & Diagnostics:
           - `bin/mp inventory manifest` / `bin/mp inventory retry` for catalog and quarantine repair.
           - Section 10 Storage Conventions Preflight added to `bin/mp-service doctor`.
         - Verification Status:
           - 197/197 RSpec tests passing, 0 Brakeman warnings, clean RuboCop, clean ERB Lint, clean Mandoc, zero em dashes (`70af64c` on `main`).
           - Launchd daemon PID active on port 32000, `/up` responding `200 OK`.
     ═══════════════════════════════════════════════════════════════════════ -->

# AGENTS.md: Media Pipeline Agent Profile & Architecture

This document defines the agent architecture, system responsibilities, and operating boundaries for the standalone Rails 8 `media-pipeline` microservice.

---

## Required Project Context & Invariants

### 1. Canonical Entity Naming & Ground Truth
- **SCMC** is strictly **Software Craftsmanship McHenry County**. It is NEVER "Software Craftsmanship Movement", "Software Craftsmanship Meetup", "Software Craftsmanship Midwest", or "Supply Chain Management". Co-founded in late 2009 by Mike Hall, Ryan Gerry, and Jim Suchy.
- **Panoramic View** is a technique: the system-cartography investigation method.
- **Panoramic View Labs** (short code `PVL`, pronounced "Pavel") is the initiative name and organizational umbrella.
- **Pavel** is the Panoramic View specialist agent.
- **zdots** is the root local-system platform for the Panoramic View initiative and capabilities.

### 2. Media Pipeline Storage Conventions
- **Channel Root**: strictly `whoistechcmty`.
- **Local NVMe Base**: `~/ai/media-pipeline/whoistechcmty/<series_slug>/<lifecycle_dir>/`.
- **Cloud Base Pattern**: `~/Library/CloudStorage/GoogleDrive-*/My Drive/ai/media-pipeline/whoistechcmty/<series_slug>/<lifecycle_dir>/`.
- **Target Series Slugs**:
  1. `the-sound-above` (The Sound Above)
  2. `errata` (The Sound Above: Errata)
  3. `ramblin-amblin` (Ramblin' & Amblin')
  4. `phalanx-duel` (Phalanx Duel)
  5. `marginalia` (UGtastic Marginalia)
- **Lifecycle Queues**:
  `staged/`, `pending/`, `processing/`, `processed/`, `failed/`, `corrupt/`, `blocked/`.
- **Zero Permanent Local Disk Footprint**: Video files reside in Google Drive and local NVMe staging during active processing. Master videos are mirrored into `processed/YYYY-MM/` in the cloud archive and evicted from local NVMe upon publication verification.

### 3. The Ponytail Principle
Premature abstraction is the most expensive technical debt because you pay maintenance, testing, and cognitive taxes on code that serves zero real callers.
Climb the 4-rung ladder from the ground up:
1. **Rung 1: Omission (YAGNI)**: If speculative, zero lines of code carry zero bugs.
2. **Rung 2: Inlining (Constants Over Config)**: Hardcode sane defaults directly in place.
3. **Rung 3: Standard Library & Procedural Simplicity**: Use language built-ins before reaching for heavy abstractions.
4. **Rung 4: Annotated Seam (`# ponytail: <rationale>`)**: When taking a deliberate shortcut, mark it explicitly with upgrade trigger.

### 4. Zero Em Dashes
Strictly zero em dashes (`\u2014`) allowed in any code, templates, documentation, or commit messages. Use colons, commas, semicolons, or parentheses.

---

## System Architecture

```text
+-------------------------------------------------------------+
|                      just3ws.localhost                      |
|        (Jekyll / Knowledge Graph / Dossiers / Transcripts)  |
+------------------------------+------------------------------+
                               | Consumes _data/video_assets.yml
                               v
+-------------------------------------------------------------+
|                  media-pipeline (Port 32000)                |
|             media-pipeline.localhost (Nginx TLS)           |
|                                                             |
|  +-----------------------+       +-----------------------+  |
|  | Solid Queue Workers   |       | Mission Control Jobs  |  |
|  | (Enrich, Publish)     |       | (Retries & Redress)   |  |
|  +-----------+-----------+       +-----------------------+  |
|              |                                              |
|              v OTLP (HTTP: 4318 / gRPC: 4317)               |
+--------------+----------------------------------------------+
               |
               v
+-------------------------------------------------------------+
|          zdots opentelemetry-collector (Port 4318)          |
+--------------+------------------------------+---------------+
               |                              |
               v                              v
      OpenObserve (5080)                 Jaeger (14318)
```

### Operational Cockpit & URLs
- **Web Cockpit**: `https://media-pipeline.localhost` (Puma bound to `http://127.0.0.1:32000`)
- **Media Asset Catalog**: `https://media-pipeline.localhost/media_assets`
- **Mission Control Jobs**: `https://media-pipeline.localhost/jobs`
- **GraphiQL IDE**: `https://media-pipeline.localhost/graphiql`
- **Database Profiling**: `https://media-pipeline.localhost/pghero`
- **Health Check**: `https://media-pipeline.localhost/up`
- **Live SSE Telemetry**: `https://media-pipeline.localhost/live/stream`

### Background Jobs (Solid Queue)
- `EnrichMediaAssetJob`: Quota-free local Metal GPU Whisper transcription, metadata extraction, audio DSP, and vector embeddings. Moves cloud master to `enriched/` buffer with 0 local SSD bytes.
- `PublishMediaAssetJob`: Quota-gated resumable video upload (1,600 units), captions upload (400 units), playlist insertion (50 units), and rolling-horizon ephemerality sweep.
- `PublishDispatchJob`: Supervises `MediaAsset.publish_ready` queue in FIFO order, checking `YoutubeQuotaService.can_afford?(:publish)` (2,050 units floor).
- `ScanIntakeQueuesJob`: Scans local and cloud intake queues across all series targets every minute.
- `EphemeralitySweepJob`: Scheduled ephemerality maintenance and playlist item deduplication.

---

## Command-Line Operations Suite (`bin/mp`)

```bash
# Check status, queues, quota, and target series
bin/mp status
bin/mp status --tsv
bin/mp status --json

# Trigger queue scan across local SSD and Google Drive
bin/mp scan

# System inventory, catalog manifest, and source audit
bin/mp inventory manifest
bin/mp inventory manifest --tsv
bin/mp inventory check /path/to/source
bin/mp inventory retry <FILE_OR_ID>

# Target synchronization from canonical data
bin/mp sync

# Service daemon control and diagnostics
bin/mp service status
bin/mp service doctor
bin/mp service restart

# Verification and quality gates
bin/mp-lint
bin/mp verify
bundle exec rspec
```

---

## Pre-Commit Verification Contract

Before every commit, run:
1. `bin/mp-lint`: Runs RuboCop, ERB Lint, Prettier, mdl, YAML validation, JSON validation, Mandoc lint, Brakeman (0 warnings), and zero em dashes check.
2. `bundle exec rspec`: 197 examples, 0 failures.
