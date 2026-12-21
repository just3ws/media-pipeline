---
title: Panoramic View: Media Publication Pipeline Cartography
slug: panoramic-view-cartography
version: 1.0.0
last_updated: "2026-10-24T19:30:00-05:00"
commit_sha: 151858f62590fa63b2f8a42e51921312389d4948
architecture_phase: production_ready
framework: Rails 8.1.4
ruby_version: 4.0.9
initiative: "Panoramic View Labs (PVL)"
system_platform: zdots
---

# Panoramic View: Media Publication Pipeline Cartography

The cross-system learning model, including the nested inverted graph, its temporal before/during/after envelope, and source-grounded comparisons with Phalanx Duel and the public Panoramic View materials, is documented in [Panoramic View: mapping the system as a complicated machine](specs/panoramic-system-as-machine.md).

This document provides a 4-dimensional system cartography of the autonomous Rails 8 Media Publication Pipeline following the Panoramic View investigation method.

## 1. Spatial Topology

The platform coordinates decoupled components across system boundaries:

```mermaid
flowchart TD
    subgraph Storage ["Storage and Cloud Layers"]
        LocalNVMe["Local NVMe SSD (~/ai/media-pipeline/)"]
        GDrive["Google Drive Cloud Archive (My Drive/ai/media-pipeline/)"]
        SQLiteDB["PostgreSQL 18 (media_pipeline_development)"]
    end

    subgraph Service ["media-pipeline Microservice (Port 32000)"]
        NginxTLS["Nginx TLS Proxy (media-pipeline.localhost)"]
        PumaServer["Puma Web Server (Port 32000)"]
        SolidQueue["Solid Queue Supervisor & Workers"]
        MissionControl["Mission Control Jobs Dashboard (/jobs)"]
        WebCockpit["Central Publication Cockpit (/media_assets)"]
        GraphQLAPI["GraphQL Engine & GraphiQL (/graphql, /graphiql)"]
    end

    subgraph External ["Upstream Services and Observability"]
        YouTube["YouTube Data API v3 (OAuth2)"]
        OTelCol["zdots otelcol-contrib (Port 4318)"]
        OpenObserve["OpenObserve (Port 5080)"]
        Jaeger["Jaeger Query (Port 16686 / 14318)"]
        Gemstash["Gemstash Mirror (Port 9292)"]
    end

    LocalNVMe --> PumaServer
    GDrive --> SolidQueue
    PumaServer --> SQLiteDB
    SolidQueue --> SQLiteDB
    PumaServer --> NginxTLS
    SolidQueue --> YouTube
    SolidQueue --> OTelCol
    PumaServer --> OTelCol
    OTelCol --> OpenObserve
    OTelCol --> Jaeger
    WebCockpit --> YouTube
```

## 2. Temporal Lifecycle

Each video asset flows through a deterministic sequence of state transitions:

```mermaid
sequenceDiagram
    autonumber
    actor Creator as Mike (Creator)
    participant Ingress as Ingress Queue (Maildir)
    participant Worker as Solid Queue Worker
    participant DSP as ffmpeg & ztranscribe
    participant YouTube as YouTube Data API
    participant Drive as Google Drive Archive
    participant Datalake as Ecosystem Datalake

    Creator->>Ingress: Drops video into pending/
    Worker->>Ingress: Polls or receives manual scan trigger
    Worker->>Worker: Transitions status from pending to processing
    Worker->>DSP: Extracts 16kHz mono audio (safe array execution)
    DSP-->>Worker: Returns audio_16k.wav
    Worker->>DSP: Runs Whisper STT transcription
    DSP-->>Worker: Emits .txt, .vtt, .srt, .json sidecars
    Worker->>YouTube: Uploads video with title, description, tags
    YouTube-->>Worker: Returns YouTube video ID
    Worker->>Drive: Moves existing Drive master to archive
    Drive-->>Worker: Verifies byte parity
    Worker->>Ingress: Removes temporary lane staging after archive verification
    Worker->>Datalake: Propagates lessons learned and transcript
    Worker->>Worker: Transitions status to processed
```

## 3. Telemetry and Evidence

1. **LTSV Structured Logging**: ANSI color codes are disabled (`config.colorize_logging = false`). Request telemetry is emitted in Labeled Tab-Separated Values (`Lograge::Formatters::LTSV`) for immediate scriptability via standard Unix tools (`awk`, `cut`, `grep`).
2. **OpenTelemetry Context**: Every HTTP request, background job, and YouTube API call propagates trace and span IDs to `otelcol-contrib` on port 4318.
3. **ActiveRecord Marginalia**: SQL queries are annotated with active controller, action, and GraphQL operation tags.
4. **Real-time SSE Stream**: The cockpit subscribes to `/live/stream` for live queue updates without client polling.

## 4. Failure and Recovery Invariants

1. **YouTube Quota Exhaustion (403 quotaExceeded)**:
   - When upstream quota is exhausted or below the publish reserve, `PublishMediaAssetJob` catches the error (or preflight gate) and returns the asset to `enriched`.
   - Local `ztranscribe` enrichment continues independently during quota cooldowns; only YouTube publishing waits until the daily reset at 2:00 AM CT (00:00 PT).
   - Once the reset timestamp passes, `PublishDispatchJob` automatically resumes publication from the `enriched` buffer.
2. **Sidecar Precedence**:
   - Structured YAML sidecars (`.yml`, `.yaml`) take precedence over raw `.txt` transcription transcripts to prevent description overflow past YouTube's 5,000 character limit.
3. **Idempotent Central Editing**:
   - Edits made via `/media_assets/:id/edit` save immediately to PostgreSQL and update disk sidecars.
   - If a YouTube video ID exists, changes propagate live to YouTube with rollback safeguards if the API rejects the payload.

## Run and observation queries

`panoramic_runs` is the canonical run index. Each run can have normalized
`panoramic_observations`; an observation may also link to a `media_asset_event`
when the run is asset-backed. Standalone subprocess runs use the same run detail
path and are reconstructed from their normalized observations without requiring
a media event. Event-only historical records remain available when their run
record exists. Missing records are reported as unavailable evidence and are not
inferred from the flow contract.

`pipeline_error_occurrences` is the append-only error evidence ledger. An
occurrence keeps its aggregate error, media asset, and Panoramic run references;
those parent records cannot be deleted while occurrences reference them. The
application model and PostgreSQL trigger reject occurrence updates and deletes.
Boundary URIs drop HTTP credentials and query strings; filesystem paths are
rejected. Retire error evidence through a future explicit retention process,
not by deleting its aggregate error or run.

## Cancellation contract rollout

`media-publication.v2` adds explicit cancellation and interruption branches.
Operator cancellation records a dedicated operator run in the same journey,
with checkpoint `lifecycle.operator_cancel` and terminal outcome `canceled`.
The v2 rollout moved targets to `media-publication.v2`; the current v3 contract
retains these branches. Historical run rows retain their stored version. The canceled run is not
a failed publication or completed end-to-end sample. Worker interruption
observations preserve the existing run identity; older runs may show
supplemental checkpoints outside their original contract. New v2 contracts
declare the interruption branch.

`media-publication.v3` carries gate context across the whole run. Every tracker
marker snapshots the initiating checkpoint, actor, intent, trigger, and
contract; the immediately previous checkpoint; and up to 32 ordered gate
decisions with bounded reason codes and dispositions. The same safe context is
stored on its normalized observation and attached to measured OpenTelemetry
spans as origin and prior-gate attributes. Asynchronous jobs recover this
context through the durable run identity, so a later error, exit, or gate keeps
the path that led there. It complements W3C trace context and remains distinct
from `trace_id` and `span_id`.

Each gateway marker also carries the gateway node's stable `gate_id`, mapping
the checkpoint to its location in the versioned flow. Entry and exit markers
capture the repository-relative instrumentation call site (`path`, method,
and line); an error marker points to the original application frame where the
exception was raised. The Panoramic trail displays both beside the event.

Publication now exposes its long-running and externally visible work as
separate checkpoints: audio conditioning, profanity bleep rendering, YouTube
resumable upload, caption sync, playlist sync, archive mirror, and overall
completion. The upload callback reports only bytes that YouTube confirms with
its resumable protocol. The trail stores byte totals and 5 percent milestones,
not the resumable session URL, authorization data, or media bytes. A final
upload acknowledgment means YouTube accepted the video object; it does not
prove public visibility, successful caption or playlist sync, archive
closeout, or later catalog synchronization. Those outcomes have their own
observations or later datalake evidence.

The context intentionally excludes cookie/session identifiers, absolute
machine-specific source paths, transcript text, exception messages, and call
stacks.
Historical observations receive reconstructed run context, ordered gate history,
and known gateway IDs during the v3 migration. Historical code locations stay
empty because the original call sites were not recorded; existing run and flow
versions remain unchanged.

## Content identity and duplication

Hydration records `intake.content_identity` when duplicate content is detected.
The duplicate outcome is distinct from cancellation and failed processing;
completion-rate denominators exclude duplicates, canceled runs and interrupted
runs. Version 2 declares this branch. Existing runs retain their version and
may show supplemental checkpoints outside their original contract.

SHA-256 is persistent content identity. Device/inode values describe only the
current local filesystem instance; local residency can change without content
identity or lifecycle changes. The source status surface reports logical and
allocated bytes without opening online-only media.

An identity-preservation check used a disposable file placed in the actual
Drive-backed source and archive folders. The macOS File Provider API returned
the same domain-scoped item identifier before and after the move. This verifies
provider identity across that supported same-volume move; it is not a Google
Drive API object-ID assertion or a guarantee for cross-volume moves.

## Operational invariants

- Publishing moves the original master from pending to archive; it does not
  delete and recopy the Drive file.
- Cancellation excludes an asset from scans, dispatch, quota recovery and
  publishing while retaining its Drive file.
- POSIX interruption is a distinct recoverable outcome. It does not count as a
  failed run and preserves source and resumable upload state.
- File identity and local residency are separate evidence. Queue state alone
  does not describe local disk use.
- Every checkpoint retains safe entry provenance and gate history through the
  next handoff or terminal outcome.

Run detail labels canceled, duplicate and interrupted terminals directly.
Cross-version comparison retains both flow IDs and represents an absent
checkpoint as `not_observed_in_baseline` or `not_observed_in_candidate`.

## Subprocess Cartography & Domain Boundaries

The media publication pipeline coordinates across explicit domain boundaries by leveraging standard BPMN 2.0 Call Activities rather than hardcoded internal subroutines:

- **Local Authoring STT (Lane 2)**: Calls `ztranscribe.v1` at entry point `raw` with an ephemeral 16kHz WAV slice, routes through `input_routing_gate` exit A, evaluates on Apple Silicon Metal GPU compute, and exits at `exit_fast_stt` back to parent Lane 2 `enrichment`. `PublishMediaAssetJob` enforces a hard fail-closed gate requiring verified `ztranscribe` `transcript_text` and `transcript_vtt` prior to upload.
- **Canonical Datalake Seeding & Distillation (Lane 4)**: Calls `ztranscribe.v1` / `zdots-brain ingest-media` via `CanonicalTranscriptionEnqueueService` directly over JSON STDIN with local authoring metadata (`source_id`, title, duration, `transcript_text`, `transcript_vtt`, primer vocabulary, and complete Panoramic correlation tuples). This bypasses fragile internet `yt-dlp` re-scraping on private/unlisted videos and executes downstream knowledge distillation and indexing before terminating at `end_canonical`.

### The Six-Layer Subsystem Health Audit

Parent workflows isolate subsystem failures through an explicit, 6-layer health audit (`ZtranscribeSubsystemHealthService`) that maps to an aggregate status (`HEALTHY`, `DEGRADED`, `UNHEALTHY`):

- **L0: Compute Silicon**: Apple Silicon Metal GPU allocation, execution threads, and hardware acceleration headroom.
- **L1: System CLI Binaries**: Executables present on PATH (`whisper-cli`, `ztranscribe`, `ffmpeg`, `ffprobe`) returning zero exit codes.
- **L2: Model Weights & Static Assets**: Active model presence (for example, `ggml-large-v3.bin`, 3.1 GB) and SHA256 integrity.
- **L3: Storage Engine & Vector Database**: Context Engine daemon HTTP health endpoint (`http://127.0.0.1:7010/health`) and PostgreSQL `pgvector`.
- **L4: Auxiliary Services**: Speaker diarization token and secondary processors.
- **L5: Telemetry & SLO Signals**: 24-hour rolling error windows with intermittent failure dampening.

If core hardware and models are healthy (L0-L4) but telemetry catches intermittent failures in the 24-hour window (L5), the subsystem reports `DEGRADED`. This alerts the operator and cools high-volume batches without halting unaffected parent stages.

## The Rosetta Stone: Treatment Planning, OKRs, SRE & Cartography

Panoramic View aligns clinical treatment planning, corporate goal-setting (OKRs), Site Reliability Engineering (SRE), and systems cartography into a unified operational vocabulary:

| Health Dimension | Clinical Treatment Planning (EHR) | Corporate Leadership (OKRs) | SRE & Systems Reliability | Panoramic View & PCMS (Cartography) |
| :--- | :--- | :--- | :--- | :--- |
| **The Friction** | Problem / Clinical Diagnosis | Strategic Bottleneck or Market Threat | Reliability Incident or Latent Debt | Tracked Friction Seam & Blast Radius |
| **The North Star** | **Treatment Goal** (Long-term client wellness and sustained autonomy) | **Objective (O)** (Inspirational, qualitative strategic destination) | **SLA** (Contractual business boundary and promise) | **System Invariant** (Zero disk waste, calm autonomy, sovereign archive) |
| **The Target** | **Objective** (Observable, time-bound behavioral milestones) | **Key Result (KR)** (Measurable, verifiable threshold: 0 to 1.0) | **SLO** (Agreed reliability threshold, e.g. 99.5% success rate) | **Target Gateway State** (Clean exit routing, whole-path p95 target) |
| **The Measurement** | Assessment Score, Vitals, Behavioral Log | Performance Metric, Milestone Completion | **SLI** (Raw quantitative metric: latency, error rate, saturation) | **Checkpoint Telemetry** (24h error count, checkpoint p95 latency) |
| **The Action** | Clinical Intervention or Therapeutic Modality | Strategic Initiative or Architectural Project | Error Budget Policy or Self-Healing Runbook | Automated Proof Harness or Isolated Degradation Seam |
| **The Continuity** | **Nurse Shift Handoff (SBAR)** | Quarterly Business Review (QBR) & Cadence | On-Call Shift Handoff & Postmortem Review | **zdots Session Handoff & Carried Context** |

## Continuity of Care: The Shift Handoff Protocol

Just as acute and behavioral healthcare relies on structured clinical shift handoffs (SBAR) to protect patient safety across rotating shifts, autonomous agent pairing and single-operator platform maintenance rely on durable session handoff files (`~/.config/adots/handoffs/YYYY-MM-DD.md`):

1. **Session Trajectory**: What architectural invariant was established or modernized during this turn.
2. **Current Vital Signs**: The live L0-L5 stack status and aggregate health evaluation.
3. **Pending News & Active Timers**: Asynchronous background jobs, YouTube upload processing, and scheduled calendar windows.
4. **Watch Items**: Active degradation signals, acceptable noise thresholds, and intermittent failure windows.
5. **Next Concrete Interventions**: Exact runbooks, proof commands, and next execution steps for the incoming shift.

## Formal Mathematical Proof & Machine Verification

Panoramic View invariants are formally proved and continuously machine-checked in CI:

- **Mathematical Specification & Proofs**: [panoramic-view-formal-proof.md](panoramic-view-formal-proof.md) and typeset Typst PDF [panoramic-view-formal-proof.pdf](panoramic-view-formal-proof.pdf).
- **Machine-Checked SMT-LIB2 Proof**: [proofs/panoramic_view.smt2](proofs/panoramic_view.smt2), the live generated surface-map proof, and supporting proof files run through `bin/mp verify-proof`. The certificate hashes every SMT input, the proof generator, and the surface-census model. Algebraic proofs establish properties of their stated models. They do not prove that production emitted every event or that an external effect succeeded. Diagram identity remains conditional on renderer injectivity; current YAML freshness is checked separately.
- **Compiled Topology Diagrams**: [diagrams/media-publication.v3.svg](diagrams/media-publication.v3.svg) and [diagrams/ztranscribe.v1.svg](diagrams/ztranscribe.v1.svg) compiled deterministically from `config/panoramic_flows/*.yml` and verified by `bin/mp diagrams check`.

## Process inventory and operating runbook

The cross-cutting surface inventory, declared ingress/egress/hold/error map,
evidence state definitions, implementation paths, and Phalanx Duel release
runbook are maintained in [Panoramic process map and Phalanx Duel runbook](panoramic-flow-and-phalanx-duel-runbook.md).
The `/panoramic` home view distinguishes catalog coverage from observed runtime
evidence. The graph endpoint carries the same flow evidence matrix and a run
evidence state. A completed run is not external-effect proof without its
reconciliation evidence.

For the business-objective-to-codepoint model, including process-local ingress/egress/error identity, metric definitions, infrastructure dependency receipts, and an illustrative privacy-intent journey, see the [intent realization contract and diagrams](specs/panoramic-intent-realization/README.md). Its SMT model checks conceptual invariants; it does not claim the illustrative privacy process is implemented here.

The boundary census keeps every unclosed interaction visible. It separates
open pairs attached to terminal runs from pairs on active, held, or unlinked
runs. Terminal-run pairs are retained as historical interruption evidence;
only active, held, or unlinked pairs fail the live conformance gate. The
conformance ledger records both totals so a zero live count cannot hide
historical evidence gaps.

The read-only governance catalog distinguishes a reviewed source revision from
the published and deployed revisions. `unknown` stays explicit when deployment
metadata is not available. Outcome definitions separate durable business and
codepoint identities from journey, run, attempt, observation, causation, trace,
and span occurrences. Their metrics specify cohort, window, unit, source, and
missing-data behavior. Upload acknowledgment is not remote visibility proof;
remote reconciliation remains a separate outcome. Monetary cost is marked
incomplete until compute cost rates and human review time are measured.

`bin/mp panoramic staged` verifies current staged files against configured
intake roots and prints logical staged boundaries without changing the files.
Staged files have no catalog identity or Panoramic journey until promotion.
Promotion starts the execution trail at the staged-to-hydration handoff. This
read-only check makes the pre-run boundary visible without claiming that a
journey exists before the pipeline records one.
