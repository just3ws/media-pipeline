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

1. `staged/`: Initial drop folder from phone or recording device (explicit operator hold).
2. `hydrating/`: Promoted recording undergoing coordinated File Provider materialization and `ffprobe` validation.
3. `pending/`: Verified intact media files awaiting local enrichment.
4. `processing/`: Actively running audio DSP and `ztranscribe` Metal GPU speech-to-text.
5. `enriched/`: Transcribed and classified masters awaiting YouTube quota and publication dispatch.
6. `processed/YYYY-MM/`: Bit-for-bit mirrored master stored in cloud archive; local NVMe SSD bytes are released.
7. `blocked/`: Editorial title review or legacy content-identity review holds.
8. `failed/`: Errored jobs with backtraces captured in `MediaAsset#error_context`.

## Daily YouTube Quota Cooldown Handling

- The YouTube Data API v3 daily upload quota resets at **2:00 AM CT (00:00 PT)**.
- When daily quota is exhausted or below the publish reserve (501 units), `PublishMediaAssetJob` defers assets to `status: :enriched`.
- Local `ztranscribe` enrichment continues independently during quota cooldowns.
- `PublishDispatchJob` and `ScanIntakeQueuesJob` automatically resume publication from the `enriched` buffer upon quota reset.

## Weighted duplicates and blockage overrides

Use `mp duplicates` from catalog evidence upward through stored metadata, filesystem state, live media metadata, and explicitly budgeted SHA-256. Treat the versioned 0–100 score as deterministic evidence weight, not probability; high confidence gates expensive reads. See `docs/duplicate-evidence-and-blockages.md` for weights, bands, and byte-identity limits. Use `mp blockages` to separate event-resolving waits from operator review and technical repair. The asset UI permits a per-asset, rationale-recorded missing-transcript override only when it is the only blocker; a no-audio failure uses the paired no-audio/transcript exception. Editorial/rights, title, identity, cancellation, and upload-reconciliation guards remain mandatory.
