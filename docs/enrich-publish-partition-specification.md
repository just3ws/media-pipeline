# Enrich / Publish Lane Partition Specification

Status: Accepted design update (2026-10-29); implementation and verification are tracked in Section 8. Parity matrix row #39.

Quota figures in this historical design record describe the original single-pool
assumption. The current model uses separate 10,000 other-endpoint units and 100
video-insert calls per Pacific Time day; resumable upload chunks do not create
additional insert calls. The live contract is `config/pipeline_stages.yml` and
the operator guidance is in `docs/owners-manual.md`.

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

Split the conveyor into independently paced enrichment and publication lanes,
with an explicit operator hold and a verified local-hydration gate before
automatic processing. Google Drive online-only files are expected inputs. The
pipeline uses an `NSFileCoordinator` read to make File Provider materialize a
source on demand, then atomically installs a verified-size local staging copy.
It emits wait heartbeats while File Provider downloads, and transient
coordination errors defer the job for retry. Operators should not need to pin
Drive files manually during normal processing.

```mermaid
flowchart LR
  staged["staged/<br/>operator hold"] --> H["HydrateMediaAssetJob<br/>queue media_hydrate, verify full local file"]
  H --> pending["pending/<br/>ready for automatic processing"]
  pending --> E["EnrichMediaAssetJob<br/>queue media_processing, WIP 1, never touches YouTube"]
  E --> enriched["enriched/ (status enriched)"]
  enriched --> D["PublishDispatchJob"]
  D --> P["PublishMediaAssetJob<br/>queue media_publish, WIP 1, quota-gated"]
  P --> processed["processed/YYYY-MM/"]
  P -- "cooldown or budget exhausted" --> enriched
  E -- error --> failed["failed/"]
  P -- error --> failed
  H -- transient or incomplete source --> retry["hydrating/<br/>deferred with bounded backoff"]
  retry --> H
```

### Lane contracts

| Lane | Job | Queue | Concurrency key | Touches YouTube | Statuses |
| --- | --- | --- | --- | --- | --- |
| Enrich | `EnrichMediaAssetJob` | `pipeline.enrich_queue` (`media_processing`) | `pipeline.concurrency_key` | Never | `pending -> processing -> enriched` |
| Publish | `PublishMediaAssetJob` | `pipeline.publish_queue` (`media_publish`) | `pipeline.publish_concurrency_key` | Always | `enriched -> publishing -> processed` |
| Hydrate | `HydrateMediaAssetJob` | `pipeline.hydrate_queue` (`media_hydrate`) | `pipeline.hydrate_concurrency_key` | Never | `staged -> hydrating -> pending` |

### Intake lifecycle and promotion contract

| State/directory | Meaning | Automatic action |
| --- | --- | --- |
| `staged/` (`staged`) | Explicit operator hold. The recording may still be uploading to Drive or require a deliberate promotion decision. | Never auto-process or auto-promote. |
| `hydrating/` (`hydrating`) | Explicitly promoted or recovered; a coordinated File Provider read materializes the source before it is atomically copied and validated in local staging. An online-only provider state is expected. | Emit wait heartbeats during provider materialization; defer transient read errors. Do not run DSP, transcription, or publishing until the staged copy passes verification. |
| `pending/` (`pending`) | Hydration completed and source passed integrity/readability checks. | Eligible for FIFO enrichment. |

Promotion is an explicit operator action. It moves the asset from `staged/` to
`hydrating/` and schedules hydration. Hydration uses a coordinated read to
materialize the Drive source, atomically installs it in local staging, and
verifies that the staged copy matches the stable expected size,
that the container can be inspected with `ffprobe`, and that configured disk
headroom is available. The Drive source may remain online-only while this copy
is in progress. Only after those checks pass does it move the source to
`pending/` and enqueue enrichment. The transition and enqueue must be
idempotent so a scanner, retry, and operator action cannot create competing
work. Hydration failure preserves the source and diagnostic details, leaves the
asset recoverable, and never marks it corrupt solely because File Provider
temporarily cannot read it. Staged assets remain excluded from automatic scans.

Detailed lane steps:

- **Enrich** stages the master locally (staging subdir `enrich/`), reads the sidecar,
  extracts EXIF and geolocation, extracts audio, transcribes (skipped if
  `transcript_text` and `transcript_vtt` exist), resolves metadata onto the asset
  (`title`, `description`, `tags`, `privacy`, `evergreen`), runs archetype
  classification, writes a version snapshot and sidecar, builds pgvector chunks,
  then moves the master `pending/ -> enriched/` and releases the staged copy.
  It runs during quota cooldown.
- **Hydrate** is an intake gate, not a processing lane. It is the only automatic
  transition from an operator-promoted `staged/` asset to `pending/`. It
  materializes and verifies the full source before the enrichment worker reads
  it. Existing local sources may pass the same verification without a cloud
  download. A retry must resume or restart safely without duplicating an
  enrichment job.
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

New AASM states: `hydrating`, `enriched`, and `publishing`. `processing` keeps
its name and now means "in the enrich lane". `staged` remains an explicit hold;
it is not eligible for automatic work. `hydrating` means promoted intake is
being materialized and verified. `pending` means ready for enrichment. `blocked`
is legacy: quota exhaustion now returns an asset to `enriched`, and
`YoutubeQuotaService.unblock_expired_assets!` drains any remaining `blocked`
records to `enriched` (if transcribed) or `pending`.

### Quota units ledger

`YoutubeQuotaService` records spend per Pacific Time day in
`quota.ledger_file` (JSON keyed by PT date). Costs come from `quota.costs`
(`captions_upload`, `playlist_insert`, `playlist_lookup`, `video_update`). The
publish preflight requires at least 501 endpoint units and, when it must create
a video, one call from the separate 100-call `videos.insert` daily bucket.
Resumable chunks are not counted as additional insert calls. When either
budget is short, the asset stays `enriched` and a cooldown is recorded
proactively, so the pipeline stops before YouTube returns HTTP 403. Reactive
handling of `QuotaExceededError` remains as a backstop.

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
- Pausing the pipeline (`/operations/pause`) pauses hydrate, enrich, and publish
  queues.

## 4. Configuration (NIST SP 800-53 CM-6)

```yaml
pipeline:
  hydrate_concurrency_key: "media_hydrate_wip_single"
  hydrate_queue: "media_hydrate"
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
  Staged, Hydrating, Pending, Enriching, Awaiting Publish, Publishing, Failed,
  Processed, and quota units remaining from the ledger.
- Cockpit queue tab: show `staged` as a held lane and `hydrating` as a distinct
  in-flight lane. Promotion is an explicit action; hydration progress and
  errors must reflect persisted state and never imply that the source is ready
  before verification passes.
- Cockpit queue tab: the former "Quota Cooldown" swimlane becomes "Enriched
  (Awaiting Publish)" and lists `enriched`, `publishing`, and legacy `blocked`.
- `/admin/operations`: `🚀 Publish Next` button (`POST /admin/operations/publish_next`).
- GraphQL `QueueMetrics`: includes `staged`, `hydrating`, `pending`, `enriched`,
  and `publishing` so API, dashboard, CLI, and SwiftBar counts agree.

## 6. Live state backfill

`bin/rails pipeline:partition_backfill` (idempotent):
`pending` or `blocked` with a transcript becomes `enriched` (master moved to
`enriched/`); `blocked` without a transcript becomes `pending`; `processing`
is left alone for the shim to finish. Existing staged assets remain staged.
Cloud-backed pending assets must pass through hydration before enrichment;
backfill must not silently promote staged assets.

## 7. Acceptance

1. During an active cooldown, scan enqueues enrichment and the asset reaches `enriched` with zero YouTube calls.
2. Publish during cooldown or with an insufficient ledger returns the asset to `enriched`, never `blocked` or `failed`.
3. Publish with `video_id` already present skips the upload and completes captions, playlist, and archive.
4. Dispatch selects the oldest enriched asset and never enqueues a second publish while one is in flight.
5. Ledger spend rolls over at the PT day boundary.
6. All suites, linters, Brakeman, mandoc, and the em dash gate pass.

## 8. End-to-end completion plan

This sequence combines the outstanding reliability, publication, editorial,
recording, repository, and SwiftBar requests. Later phases depend on the safety
gates in earlier phases. A phase is complete only when its acceptance evidence
is recorded in the relevant repository documentation or checks.

### Phase 0: Preserve and reconcile in-flight work

1. Observe any existing resumable upload until it has a terminal, attributable
   outcome. Do not restart its worker or enqueue another upload while bytes are
   still being sent.
2. Reconcile asset 290 against its exact source, database state, resumable
   receipt, and YouTube video identity. Confirm whether upload completed,
   failed, or remains resumable before taking a retry action.
3. Inspect asset 289 independently. Hydrate and validate it before retrying;
   its short transcript requires a human-approved title before publication.
4. Record outcomes and distinguish a cloud read/hydration failure from actual
   media corruption. No destructive cleanup is part of this phase.

**Exit gate:** no ambiguous active upload, no duplicate retry queued for the
same asset, and each affected asset has a documented safe next state.

### Phase 1: Make intake recoverable and operator-controlled

1. Implement the `staged -> hydrating -> pending` lifecycle and its explicit
   state in persistence, queue metrics, dashboard swimlanes, API/schema,
   SwiftBar where applicable, and CLI help.
2. Make promotion idempotent; verify File Provider materialization, stable
   expected size, readable media container, and disk safety before pending.
3. Add bounded retry/backoff, stale-hydration detection, resumable recovery,
   duplicate-job prevention, and safe handling of partial downloads.
4. Complete reusable human-operated recovery tooling with report-only defaults,
   clear repair actions, and tests for online-only, partial, valid, missing,
   and genuinely corrupt files. Retrying a failed asset queues hydration; it
   must not require Finder pinning or probe a cloud placeholder directly.
5. Ensure staged remains an intentional hold and cannot be picked up by scans.

**Exit gate:** assets 289 and 290 can be diagnosed through the same documented
commands; no cloud stub enters DSP or upload; repeated promotion/retry cannot
create duplicate jobs.

### Phase 2: Harden pipeline and publication correctness

1. Verify transitions, concurrency locks, stale job recovery, retry limits, and
   partial-failure checkpoints against persisted state and actual files. Online
   Drive sources must materialize through a coordinated read without manual
   offline pinning; local staging replacement must be atomic and size-verified.
2. Make upload retries reconcile the remote resumable session/video identity
   before starting a new upload after an ambiguous response. Never infer
   success solely from local job state or infer failure solely from a lost
   response.
3. Enforce human title review for weak or fragmentary transcripts; prevent
   automatic publication until an operator supplies or approves a grounded
   title.
4. Verify captions, playlist insertion, privacy, archival, and site sync are
   independently retryable and idempotent after video upload succeeds.
5. Ensure recovery preserves file, local record, sidecar, and remote identity
   consistency and is visible in the UI.
6. Validate the dashboard's full-window responsive layout, keyboard and screen
   reader access, swimlane semantics, live updates, progress, and persisted
   error states against API and database truth.

**Exit gate:** focused regression coverage proves safe retries at every
publication boundary and ambiguous uploads cannot create duplicate videos.

### Phase 3: Reconcile Ramblin' & Amblin' metadata and topics

1. Generate transcript-grounded title candidates with the local model and
   explicit evidence handling and collision checks. Titles must be clear,
   distinctive to humans and search systems, readable, accurate, within
   YouTube limits, and follow one series convention. In Mike's solo recordings,
   first-person statements refer to Mike Hall: titles must name Mike for his
   own actions and observations, while summaries may retain first person. Do not
   describe Mike as an anonymous man or speaker. Use "a man" only for another
   person clearly distinguished from Mike in the transcript; when identity is
   uncertain, describe the event or idea without assigning an anonymous subject.
2. Review all Ramblin' & Amblin' assets and existing YouTube titles. Treat
   sparse transcripts as human-review cases rather than inventing a subject.
3. Apply approved local titles first, then title-only remote updates while
   preserving descriptions, tags, privacy, and playlist membership.
4. Regenerate and reconcile Ramblin' & Amblin' topic ideas/prompts and
   transcript-grounded metadata topics/tags; preserve useful human-authored
   metadata and record rationale.
5. Run local/YouTube reconciliation and resolve duplicate IDs, title
   collisions, and mismatched metadata individually.

**Exit gate:** every changed title/topic has transcript or operator evidence,
local and remote metadata agree, and sparse recordings remain held.

### Phase 4: Improve authoring quality in the site repository

1. Review The Sound Above episodes -1, 0, and 1 as one editorial set: scripts,
   titles, descriptions, captions, and episode presentation/layout.
2. Make tone, terminology, reading level, spoken readability, and continuity
   consistent, humane, concise, and comprehensible.
3. Inspect existing just3ws.localhost writing, grammar, and tone tools; improve
   or add focused reusable checks without replacing editorial judgment.
4. Keep canonical episode/content authoring in the site repository and media
   processing/publication state here. Verify the lateral lookup contract
   between `media-pipeline.localhost` and `just3ws.localhost`.

**Exit gate:** the three episode surfaces pass human editorial review and
repeatable content checks, with no conflicting copies of canonical content.

### Phase 5: Recording readiness and operator surfaces

1. Verify the installed OBS templates, scenes, profiles, audio/video routing,
   teleprompter, and recording scripts against The Sound Above format and
   YouTube recording/streaming needs. Preserve installed-config checks and
   backup/rollback.
2. Improve preparation and live-operation controls in the dashboard/control
   pane where they reduce recording workload, including preflight, recording
   state, cue access, and failure feedback. Recording and stream actions remain
   explicit operator actions.
3. Verify the renamed repository-specific SwiftBar plugins are cleanly
   integrated with their owning apps. Expose actionable health, stale work,
   quota, and dependency state without
   contradicting dashboard/CLI truth.
4. Verify site health, pipeline health, OBS readiness, and cross-repo
   dependencies together in the system-level SwiftBar view.

**Exit gate:** a human can follow the preflight/playbook, prepare OBS, and find
the next safe action from dashboard or SwiftBar without guessing from stale or
conflicting status.

### Phase 6: Final health, repository hygiene, and delivery

1. Run documented read-only health, queue, source-integrity, metadata, and
   cross-system checks. Resolve actionable failures or identify external
   blockers clearly.
2. Run required lint, test, doctor, schema, and documentation checks for each
   changed repository. Verification must not publish, destructively clean up,
   record, stream, or call paid services.
3. Verify the media-pipeline extraction is complete and the site repository
   contains site/content/recording-authoring responsibilities and integration
   surfaces.
4. Review diffs for generated artifacts, local state, credentials, and
   unrelated changes. Commit and push each repository's coherent changes only
   after its checks pass.
5. Update agent guidance and operational playbooks where behavior changed;
   keep CLI `--help`, man pages, preflight playbook, relevant agent skills, and
   `AGENTS.md` aligned; leave a local handoff with commit IDs, checks, live
   health, and unresolved risks.

**Final exit gate:** both repositories are clean, committed, and pushed; the
pipeline is healthy or remaining external blockers are identified; The Sound
Above recording preflight is safe to follow.
