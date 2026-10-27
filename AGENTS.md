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

## 1. Place in the Ecosystem

Mike Hall operates a personal operating system ("zdots") across interconnected repositories. `media-pipeline` is not an isolated application: it is the autonomous media processing and publication engine for the `@whoistechcmty` YouTube channel and oral history archive.

```text
+-------------------------------------------------------------------------+
|                                  zdots                                  |
|         (Root local system platform: ~/.config/zsh, daemons, OTel)       |
+--------------------+--------------------------------+-------------------+
                     |                                |
                     v                                v
+-----------------------------------+  +----------------------------------+
|               adots               |  |              dehum               |
| (~/.homegit: global rules,        |  | (~/github.com/just3ws/dehum:     |
|  handoffs in ~/.config/adots/     |  |  forensic audio DSP restoration, |
|  handoffs/)                       |  |  60 Hz harmonic notch filters)   |
+--------------------+--------------+  +--------------+-------------------+
                     |                                |
                     +---------------+----------------+
                                     |
                                     v
+-------------------------------------------------------------------------+
|                       media-pipeline (This System)                      |
|  - Sole engine for video intake, Whisper Metal STT, pgvector indexing   |
|  - Manages two-lane workflow: Quota-free enrich vs quota-gated publish  |
|  - Publishes to YouTube Data API v3 for channel @whoistechcmty          |
|  - Runs on https://media-pipeline.localhost:32000 (launchd daemon)      |
+------------------------------------+------------------------------------+
                                     |
                                     v Synchronizes canonical outputs
+-------------------------------------------------------------------------+
|                        just3ws.github.io                                |
|  - Static portfolio site, Jekyll build (https://www.just3ws.localhost)  |
|  - Consumes: _data/video_assets.yml, _data/transcripts/                |
|  - Authoritative source for: series definitions, CareerOS datalake,     |
|    historical interviews, and knowledge graph (_data/knowledge_graph)   |
+-------------------------------------------------------------------------+
```

### Companion Repositories & Their Roles
1. **`zdots` (`~/.config/zsh`)**: Platform root. Hosts core shell infrastructure, local daemons (OpenTelemetry collector on port 4318, OpenObserve on 5080, Jaeger on 16686/14318), and platform tools.
2. **`adots` (`~/.homegit`, bare repo, work-tree `$HOME`)**: Tracks dotfiles and stores cross-tool agent handoff logs in `~/.config/adots/handoffs/`.
3. **`just3ws.github.io` (`~/github.com/just3ws/just3ws.github.io`)**: Portfolio site and CareerOS datalake. Defines canonical media intake targets in `_data/media_intake_targets.yml` and receives synced video assets and transcripts from `media-pipeline`.
4. **`dehum` (`~/github.com/just3ws/dehum`)**: Specialized forensic audio DSP engine for 60 Hz electromagnetic hum elimination, impulse micro-arcing de-clicking (`adeclick`), and linear clock-drift correction (`fix_video.sh`).
5. **`wwworkremote` (`~/github.com/wwworkremote/wwworkremote`)**: Remote engineering market datalake and career matching platform.
6. **`phalanx-duel` (`~/github.com/phalanxduel/phalanx-duel`)**: Game engine and media assets.
7. **`ugtastic` (`~/github.com/ugtastic/ugtastic.github.io`)**: Community oral history archive and legacy interview transcripts.

---

## 2. Where to Find Information & Context

When working in `media-pipeline`, do not guess or perform blind filesystem searches. Use these authoritative context retrieval mechanisms:

### Cross-Tool Handoffs (Immediate Working Context)
- Read the most recent file in `~/.config/adots/handoffs/` at the start of every session before assuming context is missing.
- Format: `~/.config/adots/handoffs/YYYY-MM-DD[-N].md`. Shared across Antigravity, Claude Code, and Codex CLI.

### System & Architecture Knowledge Graphs (`graphify`)
- **Local Media Pipeline Graph**: Query `graphify-out/graph.json` (AST nodes, dependencies, method calls, call graphs):
  ```bash
  graphify query "<topic or symbol>" --graph graphify-out/graph.json --budget 800
  graphify explain "<node>" --graph graphify-out/graph.json
  graphify path "<source>" "<target>" --graph graphify-out/graph.json
  ```
- **Global Ecosystem Graph**: Query `~/.graphify/global-graph.json` to find cross-repo connections between `media-pipeline`, `just3ws`, `dehum`, and `wwworkremote`.

### CareerOS Datalake & Historical Content (Transcripts & Dossiers)
- To search 218 past video transcripts, 28 engineering roles, and 185 writings:
  ```bash
  ruby ../just3ws.github.io/bin/query_career_datalake.rb -s "<query>"
  ```
- To inspect curated entity relationships (interviews, episodes, concepts):
  Inspect `../just3ws.github.io/_data/knowledge_graph.json`.

### Centralized Pipeline Configuration (`PipelineConfigService`)
- All system paths, storage roots, ports, and companion repo paths resolve through `PipelineConfigService` backed by `config/pipeline_stages.yml`:
  - `PipelineConfigService.site_root`: Points to `~/github.com/just3ws/just3ws.github.io`.
  - `PipelineConfigService.dehum_root`: Points to `~/github.com/just3ws/dehum`.
  - `PipelineConfigService.local_root`: Points to `~/ai/media-pipeline`.
  - `PipelineConfigService.cloud_root_pattern`: Points to `~/Library/CloudStorage/GoogleDrive-*/My Drive/ai/media-pipeline`.

---

## 3. How to Get Help & Diagnostics

### Fast Diagnostic Doctor
```bash
bin/mp service doctor
```
Verifies launchd plist, Ruby shims, storage conventions across all 5 series targets, PostgreSQL 18, OpenTelemetry on port 4318, port 32000 bindings, and disk space.

### Status & Inventory Inspection
```bash
# Check queue counts, worker state, and YouTube quota units remaining
bin/mp status
bin/mp status --tsv

# Full manifest of all 281 assets across database and disk queues
bin/mp inventory manifest
bin/mp inventory manifest --tsv

# Cross-reference an external directory or re-uploaded video
bin/mp inventory check /path/to/folder
bin/mp inventory retry <FILE_OR_ID>

# Real-time daemon and process inspection
bin/mp service status
bin/mp service logs
```

### Web Cockpits & Observability Endpoints
- **Web Cockpit**: `https://media-pipeline.localhost` (Port 32000)
- **Solid Queue Mission Control**: `https://media-pipeline.localhost/jobs` (inspect, retry, or discard background jobs)
- **Database Profiling**: `https://media-pipeline.localhost/pghero`
- **GraphQL / GraphiQL Explorer**: `https://media-pipeline.localhost/graphiql`
- **Health Check**: `https://media-pipeline.localhost/up`
- **OpenTelemetry Traces**: Jaeger query at `http://127.0.0.1:16686`, OpenObserve at `http://127.0.0.1:5080`

### AI Agent stdio Protocol (MCP)
- Stdio MCP server registered in `mcp.json` and executable at `bin/mp mcp` (`bin/mcp_server.rb`).
- Tools exposed: `status`, `inventory`, `quarantine`, `scan`.

---

## 4. Required Invariants & Ground Truth

### Canonical Entity Naming
- **SCMC** is strictly **Software Craftsmanship McHenry County**. It is NEVER "Software Craftsmanship Movement", "Software Craftsmanship Meetup", "Software Craftsmanship Midwest", or "Supply Chain Management". Co-founded in late 2009 by Mike Hall, Ryan Gerry, and Jim Suchy.
- **Panoramic View** is a technique: the system-cartography investigation method.
- **Panoramic View Labs** (short code `PVL`, pronounced "Pavel") is the initiative name and organizational umbrella.
- **Pavel** is the Panoramic View specialist agent.
- **zdots** is the root local-system platform for the Panoramic View initiative and capabilities.

### Storage Conventions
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
- **Zero Permanent Local Disk Footprint**: Raw video resides in Google Drive and local NVMe staging during active processing. Master videos are archived into `processed/YYYY-MM/` in the cloud and evicted from local NVMe upon publication verification.

### The Ponytail Principle
Premature abstraction is the most expensive technical debt because you pay maintenance, testing, and cognitive taxes on code that serves zero real callers.
Climb the 4-rung ladder from the ground up:
1. **Rung 1: Omission (YAGNI)**: If speculative, zero lines of code carry zero bugs.
2. **Rung 2: Inlining (Constants Over Config)**: Hardcode sane defaults directly in place.
3. **Rung 3: Standard Library & Procedural Simplicity**: Use language built-ins before reaching for heavy abstractions.
4. **Rung 4: Annotated Seam (`# ponytail: <rationale>`)**: When taking a deliberate shortcut, mark it explicitly with upgrade trigger.

### Zero Em Dashes
Strictly zero em dashes (`\u2014`) allowed in any code, templates, documentation, or commit messages. Use colons, commas, semicolons, or parentheses.

---

## 5. Background Jobs & Two-Lane Decoupled Workflow

1. **Quota-Free Enrichment Lane (`EnrichMediaAssetJob`)**:
   - Audio extraction to 16kHz WAV mono.
   - Apple Silicon Metal GPU Whisper transcription (RTF < 0.15).
   - Metadata generation following Kent Beck rules and zero em dashes.
   - Cadence tempo (WPM) and archetype classification.
   - Vector chunking and pgvector embeddings.
   - Promotes master video to cloud `enriched/` buffer with 0 bytes left on host SSD.
2. **Quota-Gated Publishing Lane (`PublishMediaAssetJob`)**:
   - Supervised by `PublishDispatchJob` which checks `YoutubeQuotaService.can_afford?(:publish)` (2,050 units floor).
   - Resumable video upload (1,600 units) and WebVTT captions upload (400 units).
   - Series playlist insertion (50 units).
   - Scheduled ephemerality sweep and duplicate playlist item removal (`EphemeralityService`).
   - Mirror master to cloud archive `processed/YYYY-MM/` and evict staging copy.
   - Synchronize `_data/video_assets.yml` to `just3ws.github.io` via `SiteSyncService`.

---

## 6. Pre-Commit Verification Contract

Before every commit, run:
1. `bin/mp-lint`: Runs RuboCop, ERB Lint, Prettier, mdl, YAML validation, JSON validation, Mandoc lint, Brakeman (0 warnings), and zero em dashes check.
2. `bundle exec rspec`: 197 examples, 0 failures.
3. `bin/mp service doctor`: All 10 preflight categories passing.
