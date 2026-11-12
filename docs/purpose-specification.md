# Media Pipeline System: Purpose Specification & Core Mission

## 1. Executive Summary & Purpose

The **Media Pipeline System** is an autonomous, single-operator media intake, speech-to-text transcription, metadata synthesis, and YouTube publishing platform.

Its primary purpose is to convert raw field recordings and historical studio curriculum into canonical, structured, and search-indexed knowledge assets with zero permanent local storage footprint and minimal cognitive load on the operator.

The pipeline serves Mike Hall's public and historical media corpus across four foundational tracks:

1. **Ramblin' & Amblin'** (`ramblin-amblin`): Spontaneous, unscripted field observations and systems craftsmanship reflections recorded while walking outdoors.
2. **The Sound Above** (`the-sound-above`): A 35-episode oral history and audio forensics rewatch series exploring the software craftsmanship movement, Chicago tech user groups, and the human communication layer.
3. **Studio Workbench** (`studio-workbench`): Process cinema, live engineering problem solving, audio DSP forensics, and hands-on desk investigations.
4. **Errata & Technical Demos** (`errata`): Technical screencasts, bug post-mortems, architectural walkthroughs, and code refactor recordings.

---

## 2. Core Operational Tenets

The entire media pipeline is engineered around the following non-negotiable architectural tenets:

### Tenet 1: Zero Permanent Local Disk Footprint (Zero Disk Waste)

- High-definition video files consume 1 GB to 4 GB per recording. On a 256 GB internal Apple Silicon SSD, retaining raw footage locally would quickly exhaust host disk space.
- Raw video resides strictly in Google Drive cloud storage (`CloudStorage/GoogleDrive-mike@just3ws.com/My Drive/ai/media-pipeline/`) and local NVMe staging (`~/ai/media-pipeline/`).
- Local scratch audio generated during processing (`/tmp/intake_scratch_*` or `~/.local/state/just3ws/scratch/`) is temporary and strictly evicted immediately after transcription completes.
- The same Drive master is moved into year-month cloud archives (`processed/YYYY-MM/`) and evicted from local SSD staging upon verification.

### Tenet 2: Strict Single-Worker Serial Concurrency (1-Item WIP Limit)

- Media processing requires intensive Apple Silicon hardware resources (FFmpeg audio extraction, Metal GPU neural inference via `whisper-cpp`, and multi-gigabyte HTTPS network chunk streaming).
- Each hydration, enrichment, and publication lane has a one-item WIP limit. Separate lanes may overlap; downloaded Drive residency is not bounded by active WIP.
- Prevents thermal throttling, memory exhaustion, and fan noise during live work or audio recording sessions.

### Tenet 3: Strict FIFO Queue Discipline by File Age

- Ingress candidates across all channels and series are sequenced strictly by file age (APFS file creation timestamp / birthtime, falling back to modification time).
- Guarantees chronological publication order and prevents newer uploads from starving older recordings in the queue.

### Tenet 4: Sovereign Archiving & Digital Ephemerality

- Active public content follows a rolling-horizon ephemerality policy.
- For field recordings, the channel keeps the newest two videos within a 3-day active horizon public on YouTube and in the primary series playlist (`PLNtb969T2-l0`).
- Older videos are autonomously rolled into a sovereign private archive playlist (`PLYCKmHMYvC7s`) on YouTube, while full-text transcripts and rich YAML dossiers are permanently preserved in the local site repository.

### Tenet 5: Bidirectional Metadata Persistence & Sovereignty

- Video titles, descriptions, and tags generated during processing must be persisted locally in human-readable sidecars (`~/.local/state/just3ws/sidecars/<target>/<stem>.yml`) and the static site data lake (`_data/video_assets.yml`).
- The operator must be able to inspect, edit, and push revised metadata directly to YouTube via REST/CLI without requiring video re-upload.

### Tenet 6: Self-Describing Observability & Diagnostic Transparency

- The pipeline exposes real-time telemetry via Server-Sent Events (SSE), OpenTelemetry traces/spans, LTSV wide logs, and macOS SwiftBar status.
- Every subprocess execution emits structured events, records performance latencies against formal Service Level Objectives (SLOs), and provides one-click quarantine diagnostics and requeue controls.

### Tenet 7: State-Aware Lifecycle Administration & Pre-Flight Control

- The operator can inspect any local record at inception (e.g. while in `pending` or `processing`).
- When an asset is `pending`, the operator can set pre-flight titles, descriptions, and tags which will be respected as canonical overrides when the worker begins processing.
- The administration interface displays the active pipeline state and subprocess progress to prevent race conditions during active processing.
- Once published, the operator has an explicit choice: save edits locally only, or push them directly to YouTube via `videos.update` without video re-upload.

### Tenet 8: Local Sovereign AI & pgvector Search

- All embeddings and language models execute 100% locally on Apple Silicon Metal GPUs with zero external API calls, latency, or subscription fees.
- Transcripts are parsed into timestamp-preserving chunks indexed with PostgreSQL 18 `pgvector` (768-dim nomic-embed) and `tsvector` full-text search.
- Hybrid search is unified via Reciprocal Rank Fusion (RRF), while local conversational RAG answers questions grounded strictly in transcript evidence with exact playback jump links.

### Tenet 9: Sovereign Operations Health & First-Party Analytics

- The operator supervises runtime health, memory RSS, disk capacity, and background worker concurrency via a dedicated Process Health deck (`/admin/operations`).
- Ahoy sovereign analytics (`/ahoy`) records user engagement locally with zero external tracking pixels or third-party cookies.
- Automated recurring jobs (`MaintenanceVacuumJob`) execute weekly PostgreSQL database optimization (`VACUUM ANALYZE`) on vector and analytics tables without operator intervention.

---

## 3. System Context & Component Topology

```mermaid
graph TD
    classDef mobile fill:#fef3c7,stroke:#d97706,stroke-width:2px,color:#92400e;
    classDef cloud fill:#e0f2fe,stroke:#0284c7,stroke-width:2px,color:#075985;
    classDef engine fill:#dcfce7,stroke:#16a34a,stroke-width:2px,color:#166534;
    classDef zdots fill:#f3e8ff,stroke:#9333ea,stroke-width:2px,color:#6b21a8;
    classDef ui fill:#f1f5f9,stroke:#475569,stroke-width:2px,color:#0f172a;

    Mobile["📱 Mobile Field Device (Camera / Pixel)"]:::mobile -->|Uploads Video| GDrive["☁️ Google Drive Cloud Storage"]:::cloud
    GDrive -->|Syncs Virtual File| Ingress["📁 pending/ Maildir Queue"]:::cloud

    subgraph "Local Execution Engine (Apple Silicon)"
        Conveyor["⚙️ Pipeline Conveyor (ProcessMediaAssetJob)"]:::engine
        LockGuard["🔒 Single-Worker WIP Gate (Limit: 1)"]:::engine
        DSP["🎧 FFmpeg Audio Extractor (16kHz WAV)"]:::engine
        STT["⚡ ztranscribe + whisper-cpp (Metal GPU)"]:::zdots
        Synthesizer["📝 Metadata & Speech Hook Synthesizer"]:::engine
        SidecarExport["💾 Persistent YAML Sidecar (~/.local/state/just3ws/sidecars)"]:::engine
        VectorIndexing["🧠 pgvector Indexing (Nomic Embed 768-dim)"]:::zdots
    end

    Ingress --> Conveyor
    Conveyor --> LockGuard
    LockGuard --> DSP
    DSP --> STT
    STT --> Synthesizer
    Synthesizer --> SidecarExport
    STT --> VectorIndexing

    subgraph "External & Downstream Publication"
        YouTube["▶️ YouTube Data API v3 (Video, Captions, Playlists)"]:::cloud
        SiteLake["🗄️ Site Data Lake (_data/transcripts, video_assets.yml)"]:::ui
        Ephemerality["⏳ Ephemerality Reconciler (Vault Playlist)"]:::cloud
    end

    Synthesizer --> YouTube
    Synthesizer --> SiteLake
    YouTube --> Ephemerality

    subgraph "Operator Cockpit Surfaces"
        Cockpit["📊 Operations Cockpit (127.0.0.1:32000)"]:::ui
        OpsAdmin["🩺 Process Health & Supervisor (/admin/operations)"]:::ui
        AnalyticsDeck["📈 Ahoy Sovereign Analytics (/ahoy)"]:::ui
        LocalRAG["💬 Local AI RAG & Hybrid Search (/api/ask)"]:::ui
        SwiftBar["🍏 macOS SwiftBar Telemetry Shim"]:::ui
        CLI["🛠️ CLI Tools (bin/mp, bin/mp-service, bin/mp-metadata)"]:::ui
    end

    Conveyor -.-> Cockpit
    Conveyor -.-> SwiftBar
    Conveyor -.-> OpsAdmin
    Conveyor -.-> AnalyticsDeck
    VectorIndexing -.-> LocalRAG
    CLI -.-> Conveyor
```

---

## 4. Key Publishing Tracks & Content Calibration

| Series Target | Slug | Publishing Mode | Auto Hook Title | Ephemerality Policy | Primary Playlist |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Ramblin' & Amblin'** | `ramblin-amblin` | Unscripted field notes | Enabled (Apfel / local LLM grounded) | Rolling 3-day / 2 public active videos, older rolled to Vault (`PLYCKmHMYvC7s`) | `PLNtb969T2-l0` |
| **The Sound Above** | `the-sound-above` | Studio oral history | Dossier-driven (35 curriculum episodes) | Permanent public curriculum | `PLVcmLmfz2uyA` |
| **Studio Workbench** | `studio-workbench` | Process cinema & live investigation | Auto-titled with date and topic | Unlisted by default | `PL_STUDIO_WORKBENCH_PENDING` |
| **Errata** | `errata` | Screencasts / Post-mortems | Auto-titled with date and topic | Unlisted by default | `PLKPAHha6I990` |
| **Phalanx Duel** | `phalanx-duel` | Game demonstrations & design retrospectives | Auto-titled with date and topic | Public / Unlisted | `PLHenvAZhJjHo` |
| **UGtastic Marginalia** | `marginalia` | Historical channel artifacts | Dossier / sidecar-driven | Public archive | `PLCun5kLIQkSQ` |

---

## 5. Non-Negotiable Engineering Constraints

1. **Zero Em Dashes**: All titles, descriptions, documentation, commit messages, and logs must be 100% free of Unicode em dashes (`\u2014`) or double hyphens with surrounding spaces (`--`).
2. **Apple Silicon Hardware Safety**: Ingress copy operations must use user-space chunk streaming with retry backoff to survive macOS APFS FileProvider cloud download latency without deadlocking.
3. **Canonical Naming**: SCMC is strictly **Software Craftsmanship McHenry County**. Never Chicago, Midwest, or Movement.

## Lifecycle administration contract

An operator may explicitly cancel an unpublished idle asset or request cancellation of active work. Cancellation preserves
the source and audit history and excludes the asset from intake and dispatch.
Restoration returns to its recorded prior state; it never silently publishes.
Active work honors requests at safe checkpoints. A saved remote ID or upload session requires reconciliation before cancellation completes. Process interruption is a separate
operational outcome and must never infer an editorial cancellation.

Local residency is independent of lifecycle status: online-only Drive masters
remain valid inputs. Reading them can materialize a local File Provider copy;
removing that download preserves the cloud master. Lane staging is a separate
temporary working copy. No cleanup may delete a master to evict its local bytes.

Lifecycle invariants:

- Publishing moves the original master from pending to archive while preserving
  its Drive identity. It must not delete and recopy the master.
- Cancellation is a terminal operator decision. It excludes the asset from
  scans, dispatch, quota recovery and publishing; it never removes the Drive
  file. File removal is a separate operator action.
- A POSIX interruption is an operational outcome, not cancellation or failure.
  Durable source paths and upload sessions remain available for recovery.
- File identity and local residency are reported separately. A folder move
  does not imply a new file, and queue state does not establish local disk use.

### Content identity and explicit reprocessing

Content SHA-256 identifies a canonical byte sequence independently of paths,
local inode residency and publication identity. Byte-identical restaging stops
as a duplicate linked to the original asset. Historical unverified identities
remain visible as review holds. Reprocessing is an explicit operator action
on the canonical asset and retains existing YouTube identity. Cancellation,
duplicates and process interruptions are distinct outcomes in Panoramic View;
they are excluded from ordinary failure-rate denominators.
