---
name: media-pipeline-operator
description: Operates, monitors, and audits the zero-disk-waste media intake and YouTube publishing pipeline across all channels and playlists (Ramblin' & Amblin', The Sound Above, Errata, Phalanx Duel, UGtastic Marginalia). Manages Maildir queues, Concurrency Locks, Solid Queue background jobs, SSE telemetry, SwiftBar status, and YouTube API quota cooldowns.
---

# Media Pipeline Operator

The `media-pipeline-operator` oversees day-to-day ingest, background processing, quota management, and publication dispatch for the standalone Rails 8 `media-pipeline` microservice.

## Operational Cockpit & URLs

- **Local Web Cockpit**: `https://media-pipeline.localhost/`
- **Media Asset Catalog**: `https://media-pipeline.localhost/media_assets`
- **Mission Control Jobs**: `https://media-pipeline.localhost/jobs`
- **GraphiQL IDE**: `https://media-pipeline.localhost/graphiql`
- **Database Profiling**: `https://media-pipeline.localhost/pghero`
- **Health Check**: `https://media-pipeline.localhost/up`
- **Live SSE Telemetry**: `https://media-pipeline.localhost/live/stream`

## Command-Line Operations Suite

All operator tools follow the `mp` namespaced command suite:

```bash
# Check high-level pipeline status (Terminal or TSV)
mp-status
mp-status --tsv
mp-status --json

# Trigger queue scan across local SSD and Google Drive
mp-scan

# Sync media targets from canonical media_intake_targets.yml
mp-sync

# Query queue breakdown, failed root causes, and blocked holds
mp query
mp query --summary
mp query --failed
mp query --blocked
mp query --workers
mp query --json

# Intelligently retry or resume assets
mp retry <ASSET_ID>
mp retry <ASSET_ID> --force
mp retry --all-failed

# Resume paused Solid Queue lanes and dispatch publications
mp resume

# Inspect daily activity reports and rate limit timeline
mp report
mp report -t 7

# Verify complete subsystem health and API authentication
mp-verify
mp service doctor

# Trigger automated database and Maildir state backup
mp-backup
```

## Queue State Machine & Maildir Layout

Queues exist across both local NVMe SSD (`~/ai/media-pipeline/whoistechcmty/<target>/`) and Google Drive cloud storage (`My Drive/ai/media-pipeline/whoistechcmty/<target>/`):

1. `staged/`: Initial drop folder from phone or recording device.
2. `pending/`: Verified intact media files awaiting processing.
3. `processing/`: Actively running audio DSP, speech-to-text, or YouTube upload.
4. `processed/YYYY-MM/`: Bit-for-bit mirrored master stored in cloud archive; local NVMe SSD bytes are released.
5. `blocked/`: Quota-deferred uploads safely parked awaiting 2:00 AM CT reset.
6. `failed/`: Errored jobs with backtraces captured in `MediaAsset#error_context`.

## Daily YouTube Quota Cooldown Handling

- The YouTube Data API v3 daily upload quota resets at **2:00 AM CT (00:00 PT)**.
- When daily quota is exhausted, workers transition assets to `status: :blocked`.
- Large video files are quarantined in Google Drive, releasing local NVMe space.
- The background daemon (`ScanIntakeQueuesJob` and `com.just3ws.media-pipeline`) automatically resumes ingestion upon quota reset.
