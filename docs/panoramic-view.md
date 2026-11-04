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
   - When upstream quota is exhausted, workers catch the error and transition the affected asset to `blocked`.
   - The queue scanner pauses ingestion of new heavy videos until the daily reset at 2:00 AM CT (00:00 PT).
   - Once the reset timestamp passes, `blocked` assets auto-resume processing.
2. **Sidecar Precedence**:
   - Structured YAML sidecars (`.yml`, `.yaml`) take precedence over raw `.txt` transcription transcripts to prevent description overflow past YouTube's 5,000 character limit.
3. **Idempotent Central Editing**:
   - Edits made via `/media_assets/:id/edit` save immediately to SQLite and update disk sidecars.
   - If a YouTube video ID exists, changes propagate live to YouTube with rollback safeguards if the API rejects the payload.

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
