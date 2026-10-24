---
title: Media Publication Pipeline
slug: media-pipeline
version: 1.0.0
last_updated: "2026-10-24T09:15:00-05:00"
architecture_phase: production_ready
framework: Rails 8.1.4
ruby_version: 4.0.6
service_endpoints:
  public_proxy: "https://media-pipeline.localhost"
  puma_bind: "http://127.0.0.1:32000"
  opentelemetry: "http://127.0.0.1:4318"
  openobserve: "http://127.0.0.1:5080"
  jaeger_query: "http://127.0.0.1:16686"
  gemstash_mirror: "https://gemstash.localhost"
  lateral_reference: "https://www.just3ws.localhost"
subsystems:
  background_jobs: Solid Queue (threaded supervisor)
  caching: Solid Cache
  websockets: Solid Cable
  state_machine: AASM
  observability: OpenTelemetry SDK, Lograge JSON, Marginalia
  local_ai: RubyLLM (llama-server 127.0.0.1:11500)
cli_namespace: "mp-*"
---

# Media Publication Pipeline

Autonomous video intake, speech-to-text transcription, OpenTelemetry telemetry, and YouTube publication platform for the `@whoistechcmty` channel.

## Architectural Topology

```
┌─────────────────────────────────────────────────────────────┐
│                      just3ws.localhost                      │
│        (Jekyll / Knowledge Graph / Dossiers / Transcripts)  │
└──────────────────────────────┬──────────────────────────────┘
                               │ Lateral Read-Only Reference
                               ▼
┌─────────────────────────────────────────────────────────────┐
│                  media-pipeline (Port 32000)                │
│             media-pipeline.localhost (Nginx TLS)           │
│                                                             │
│  ┌───────────────────────┐       ┌───────────────────────┐  │
│  │ Solid Queue Workers   │       │ Mission Control Jobs  │  │
│  │ (Ingest, STT, Upload) │       │ (Retries & Redress)   │  │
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
6. **Local Gemstash Mirroring**: Bundler queries `https://gemstash.localhost` for fast local caching and offline resilience.

## Unified CLI Namespace (`mp-*`)

All command-line operations use the `mp` dispatcher or standalone `mp-*` utilities:

- `mp status` (`mp-status`): Real-time queue metrics, worker status, and quota.
- `mp scan` (`mp-scan`): Trigger immediate scan of Maildir ingress queues.
- `mp sync` (`mp-sync`): Synchronize target series from canonical definitions.
- `mp backup` (`mp-backup`): Create or list timestamped, gzip SQLite snapshots.
- `mp mcp` (`mp-mcp`): Run Model Context Protocol stdio server for AI agents.
- `mp swiftbar` (`mp-swiftbar`): Output status pulse for macOS SwiftBar menu bar.
- `mp verify` (`mp-verify`): Run complete quality gates, tests, and security audits.

## Target Playlists

- `ramblin-amblin`: Ramblin' & Amblin' field notes (`PLNtb969T2-l0`)
- `the-sound-above`: UGtastic technical rewatches (`PLVcmLmfz2uyA`)
- `errata`: Technical readings, code reviews, and demos (`PLKPAHha6I990`)
- `phalanx-duel`: Phalanx Duel game demonstrations (`PLHenvAZhJjHo`)
- `marginalia`: UGtastic historical archive marginalia (`PLCun5kLIQkSQ`)

## Documentation

- [Architecture & Design](docs/architecture.md)
- [Entity-Relationship Diagram](docs/erd.md)
- [CLI Reference](docs/cli.md)
- [Operations & Runbooks](docs/operations.md)
- [OpenAPI Specification](docs/openapi.yaml)
- [Man Page (mandoc)](docs/man/mp.1)
