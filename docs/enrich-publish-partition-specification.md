# Enrich / Publish Lane Partition Specification

Status: Accepted (2026-10-27). Parity matrix row #39.

## 1. Problem

`ProcessMediaAssetJob` ran the whole conveyor (stage, EXIF, audio, Whisper,
metadata, quota preflight, upload, captions, playlist, ephemerality, archive,
site sync, vector index) as one job behind one concurrency slot, and
`ScanIntakeQueuesJob` halted entirely while the YouTube quota cooldown was
active. YouTube allows roughly 4 to 5 publishes per day (10,000 units, upload
1,600 + captions 400 + playlist 50). Once that budget was spent, local Metal
GPU transcription stopped too, so the transcription backlog could never burn
down ahead of publication.

## 2. Decision

Split the conveyor into two independently paced lanes joined by an ordered,
zero-local-byte buffer.

```mermaid
flowchart LR
  pending["pending/"] --> E["EnrichMediaAssetJob<br/>queue media_processing, WIP 1, never touches YouTube"]
  E --> enriched["enriched/ (status enriched)"]
  enriched --> D["PublishDispatchJob"]
  D --> P["PublishMediaAssetJob<br/>queue media_publish, WIP 1, quota-gated"]
  P --> processed["processed/YYYY-MM/"]
  P -- "cooldown or budget exhausted" --> enriched
  E -- error --> failed["failed/"]
  P -- error --> failed
```

### Lane contracts

| Lane | Job | Queue | Concurrency key | Touches YouTube | Statuses |
| --- | --- | --- | --- | --- | --- |
| Enrich | `EnrichMediaAssetJob` | `pipeline.enrich_queue` (`media_processing`) | `pipeline.concurrency_key` | Never | `pending -> processing -> enriched` |
| Publish | `PublishMediaAssetJob` | `pipeline.publish_queue` (`media_publish`) | `pipeline.publish_concurrency_key` | Always | `enriched -> publishing -> processed` |

Detailed lane steps:

- **Enrich** stages the master locally (staging subdir `enrich/`), reads the sidecar,
  extracts EXIF and geolocation, extracts audio, transcribes (skipped if
  `transcript_text` and `transcript_vtt` exist), resolves metadata onto the asset
  (`title`, `description`, `tags`, `privacy`, `evergreen`), runs archetype
  classification, writes a version snapshot and sidecar, builds pgvector chunks,
  then moves the master `pending/ -> enriched/` and releases the staged copy.
  It runs during quota cooldown.
- **Publish** checks cooldown and the units ledger, stages the master
  (staging subdir `publish/`), uploads (skipped if `video_id` is present),
  uploads captions, inserts into the playlist, reconciles ephemerality,
  archives `enriched/ -> processed/YYYY-MM/` (a rename on the same Drive
  volume, no data copy), and syncs to the canonical site.
- **Dispatch** (`PublishDispatchJob`) enqueues exactly one publish for the
  oldest `enriched` asset (ordered by `recorded_at`, then `created_at`) when
  no publish is in flight, the cooldown is clear, and the ledger can afford
  one full publish. It is triggered after every enrich, after every publish,
  by `ScanIntakeQueuesJob`, and by `config/recurring.yml` every 15 minutes.

### Status model

New AASM states: `enriched`, `publishing`. `processing` keeps its name and
now means "in the enrich lane" (no UI or API rename churn). `blocked` is
legacy: quota exhaustion now returns an asset to `enriched`, and
`YoutubeQuotaService.unblock_expired_assets!` drains any remaining `blocked`
records to `enriched` (if transcribed) or `pending`.

### Quota units ledger

`YoutubeQuotaService` records spend per Pacific Time day in
`quota.ledger_file` (JSON keyed by PT date). Costs come from `quota.costs`
(`video_upload`, `captions_upload`, `playlist_insert`, `video_update`). The
publish preflight requires `remaining >= video_upload + captions_upload +
playlist_insert`. When the budget is short, the asset stays `enriched` and a
cooldown is recorded proactively, so the pipeline stops before YouTube returns
HTTP 403. Reactive handling of `QuotaExceededError` remains as a backstop.

### Storage and WIP

- Staging is partitioned per lane (`storage.staging_dir/enrich`,
  `storage.staging_dir/publish`), each with its own WIP 1 guard, so peak NVMe
  usage is two masters. `safety_floor_gb` is checked before every stage.
- The enriched buffer is unbounded by design: masters stay in cloud storage
  (0 local bytes).
- Archive moves the cloud master instead of copying, which also fixes the
  leak where a published master stayed behind in `processing/`.

## 3. Seams and compatibility

- `ProcessMediaAssetJob` remains as a compatibility shim (GraphQL
  `retryAsset`, `OperationsController#requeue`, queued legacy jobs): it routes
  to `EnrichMediaAssetJob` for unenriched assets and `PublishMediaAssetJob`
  for enriched assets.
- Shared behavior lives in concerns, not copied: `MediaStaging` (staging,
  `StagingDeferred`, disk headroom), `MediaEnrichmentSteps` (sidecar, audio,
  transcription, metadata resolution), `MediaLaneFailure` (failed transition,
  error log, triage event).
- `RetroactiveEnrichmentService` calls `EnrichMediaAssetJob` helpers.
- Pausing the pipeline (`/operations/pause`) pauses both lane queues.

## 4. Configuration (NIST SP 800-53 CM-6)

```yaml
pipeline:
  concurrency_key: "media_processing_wip_single"   # enrich lane
  publish_concurrency_key: "media_publish_wip_single"
  enrich_queue: "media_processing"
  publish_queue: "media_publish"
  publish_dispatch_schedule: "every 15 minutes"
quota:
  costs: { video_upload: 1600, captions_upload: 400, playlist_insert: 50, video_update: 50 }
  ledger_file: "~/.local/state/just3ws/youtube_quota_ledger.json"
```

`PipelineConfigService.validate!` enforces distinct concurrency keys,
distinct queue names, and a positive integer `daily_budget`.

## 5. Surfaces

- SwiftBar: title `<symbol> P:<pending> E:<enriched>`; overview lines for
  Pending, Enriching, Awaiting Publish, Publishing, Failed, Processed, and
  quota units remaining from the ledger.
- Cockpit queue tab: the former "Quota Cooldown" swimlane becomes "Enriched
  (Awaiting Publish)" and lists `enriched`, `publishing`, and legacy `blocked`.
- `/admin/operations`: `🚀 Publish Next` button (`POST /admin/operations/publish_next`).
- GraphQL `QueueMetrics`: adds `enriched` and `publishing`.

## 6. Live state backfill

`bin/rails pipeline:partition_backfill` (idempotent):
`pending` or `blocked` with a transcript becomes `enriched` (master moved to
`enriched/`); `blocked` without a transcript becomes `pending`; `processing`
is left alone for the shim to finish.

## 7. Acceptance

1. During an active cooldown, scan enqueues enrichment and the asset reaches `enriched` with zero YouTube calls.
2. Publish during cooldown or with an insufficient ledger returns the asset to `enriched`, never `blocked` or `failed`.
3. Publish with `video_id` already present skips the upload and completes captions, playlist, and archive.
4. Dispatch selects the oldest enriched asset and never enqueues a second publish while one is in flight.
5. Ledger spend rolls over at the PT day boundary.
6. All suites, linters, Brakeman, mandoc, and the em dash gate pass.
