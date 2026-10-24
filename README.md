# Media Publication Pipeline

Autonomous video intake, forensic audio DSP, speech transcription, OpenTelemetry telemetry, and YouTube publication platform for the `whoistechcmty` channel.

## Architecture

```
┌─────────────────────────────────────────────────────────────┐
│                      just3ws.localhost                      │
│        (Jekyll / Knowledge Graph / Dossiers / Transcripts)  │
└──────────────────────────────┬──────────────────────────────┘
                               │ Lateral Read-Only API / MCP
                               ▼
┌─────────────────────────────────────────────────────────────┐
│                  media-pipeline (Rails App)                 │
│                                                             │
│  ┌───────────────────────┐       ┌───────────────────────┐  │
│  │ Solid Queue Workers   │       │ Mission Control Web UI│  │
│  │ (Ingest, DSP, Upload) │       │ (Retries, Redress)    │  │
│  └───────────┬───────────┘       └───────────────────────┘  │
│              │                                              │
│              ▼ OTLP (HTTP: 4318 / gRPC: 4317)               │
└──────────────┼──────────────────────────────────────────────┘
               │
               ▼
┌─────────────────────────────────────────────────────────────┐
│          zdots opentelemetry-collector (Port 4318)          │
│               (Active PID 876, PHI Redaction)               │
└──────────────┬──────────────────────────────┬───────────────┘
               │                              │
               ▼                              ▼
      OpenObserve (5080)                 Jaeger (14318)
```

## Key Capabilities

1. **Clean Architectural Boundaries**: Separates media ingestion, audio extraction, Whisper transcription, and YouTube Data API publishing from the static personal portfolio site (`just3ws.github.io`).
2. **Safe Array Execution**: Invokes `ffmpeg`, `ztranscribe`, and external utilities via direct argument arrays (`Open3.capture3(*args)`). Zero shell string interpolation or escaping failures on filenames with quotes, spaces, or symbols.
3. **Redress via Mission Control**: Built-in web cockpit at `/jobs` to view queued, in-flight, failed, and blocked jobs. Inspect backtraces, edit metadata inline, and retry failed jobs with a single click.
4. **OpenTelemetry Telemetry**: Emits spans and traces directly to the zdots-managed `opentelemetry-collector` on port 4318, streaming to OpenObserve (5080) and Jaeger (14318).
5. **Zero Disk Waste**: Releases local video masters on Apple Silicon NVMe SSD once bit-for-bit mirrored to the Google Drive cloud archive.

## Quick Start

```bash
# Prepare database
bin/rails db:prepare

# Sync targets from canonical config
bin/rails runner "TargetSyncService.sync"

# Start web dashboard and Mission Control
bin/rails server -p 3003

# Start Solid Queue supervisor
bin/jobs
```

## Target Series

- `ramblin-amblin`: Ramblin' & Amblin' field notes (`PLNtb969T2-l0`)
- `the-sound-above`: UGtastic technical rewatches (`PLVcmLmfz2uyA`)
- `errata`: Technical readings, code reviews, and demos (`PLKPAHha6I990`)
- `phalanx-duel`: Phalanx Duel game demonstrations (`PLHenvAZhJjHo`)
- `marginalia`: UGtastic historical archive marginalia (`PLCun5kLIQkSQ`)
