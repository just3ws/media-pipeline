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
       - ON-DEMAND STORAGE SWITCHOVER & INCIDENT REMEDIATION (2026-10-27):
         Resolved local SSD storage exhaustion triggered by Google Drive consolidation:
         - Root Cause & Architecture Invariant:
           - Google Drive "Folders from your computer" (My Mac) forces local disk downloads and does not support on-demand files.
           - `/Users/mike/ai` was unregistered from "My Mac" in Google Drive Preferences.
           - `$HOME/ai/media-pipeline` is established as an on-demand symlink to Google Drive's native Apple FileProvider stream (`~/Library/CloudStorage/GoogleDrive-mike@just3ws.com/My Drive/ai/media-pipeline`).
           - All 82 archive video files in `processed/YYYY-MM/` and all staged items carry `compressed,dataless` attributes (0 bytes on local SSD).
           - Available local SSD space recovered from 473 MB to 18 GB.
         - Quarantine & Perceived Corruption Triage:
           - Investigated all files in `corrupt/` (Assets 286, 287, 288, 289, 290) and `failed/` (Asset 285).
           - All 6 files verified 100% valid MP4s via ffprobe; their quarantine had been triggered by the disk exhaustion stall (< 10 GB safety floor).
           - Restored all 6 assets to `pending/`, cleared error states, and cleared corrupt/failed directories.
           - Updated `IntakeQuarantineService` to resolve symlinked realpaths so FileProvider cloud virtual placeholders are never quarantined prematurely.
         - Verification Status:
           - 197/197 RSpec tests passing, 0 Brakeman warnings, clean RuboCop, clean ERB Lint, clean Mandoc, zero em dashes.
           - `bin/mp-service doctor`: 0 errors, 0 warnings (100% healthy).
           - `bin/mp status`: Service Health OPERATIONAL (13 staged, 6 pending, 0 processing, 0 blocked, 0 failed, 275 processed).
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

### Storage Conventions & On-Demand Invariants
- **Channel Root**: strictly `whoistechcmty`.
- **Local Ingress Symlink**: `~/ai/media-pipeline` is a symbolic link pointing directly to `~/Library/CloudStorage/GoogleDrive-mike@just3ws.com/My Drive/ai/media-pipeline`.
- **Cloud Base Pattern**: `~/Library/CloudStorage/GoogleDrive-*/My Drive/ai/media-pipeline/whoistechcmty/<series_slug>/<lifecycle_dir>/`.
- **Google Drive Sync Invariant**:
  `/Users/mike/ai` MUST NOT be registered under "Folders from your computer" (`My Mac`) in Google Drive Preferences. Google Drive's "My Mac" engine does not support on-demand dataless files and forces complete local SSD downloads of all files in the tree. On-demand streaming operates exclusively through Google Drive's "Folders from Drive" (`My Drive` / Apple FileProvider).
- **Target Series Slugs**:
  1. `the-sound-above` (The Sound Above)
  2. `errata` (The Sound Above: Errata)
  3. `ramblin-amblin` (Ramblin' & Amblin')
  4. `phalanx-duel` (Phalanx Duel)
  5. `marginalia` (UGtastic Marginalia)
- **Lifecycle Queues**:
  `staged/`, `pending/`, `processing/`, `processed/`, `failed/`, `corrupt/`, `blocked/`.
- **Zero Permanent Local Disk Footprint**: Raw video resides in Google Drive and local NVMe staging during active processing. Master videos are archived into `processed/YYYY-MM/` in the cloud and evicted from local NVMe upon publication verification.

### Storage Triage & Incident Runbook
If local SSD space degrades or Google Drive triggers a flood of downloads:
1. **Immediate Pause**: Open Google Drive menu bar icon and select "Pause Syncing".
2. **Verify My Mac Roots**: Check `sqlite3 ~/Library/Application\ Support/Google/DriveFS/root_preference_sqlite.db "SELECT * FROM roots;"`. The table MUST be empty. If `ai` is present, remove it in Google Drive Preferences > My Mac > Stop syncing.
3. **Purge Temp Buffers**: Delete any partial download chunks: `rm -rf ~/ai/.tmp.drivedownload`.
4. **Verify Symlink Integrity**: Ensure `~/ai/media-pipeline` points to `~/Library/CloudStorage/GoogleDrive-*/My Drive/ai/media-pipeline`.
5. **Triage Perceived Corrupt/Failed Files**:
   - Check quarantine ledger: `cat ~/.local/state/just3ws/corrupt_intake.ltsv`.
   - Test container validity: `ffprobe -v error -show_entries format=duration <FILE>`.
   - If ffprobe succeeds, the file was quarantined due to a disk space stall (< 10 GB safety floor in `MediaStaging`), not actual corruption.
   - Restore using `bin/mp inventory retry <FILENAME_OR_ID>` or move from `corrupt/` back to `pending/`.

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
