---
title: Media Pipeline Workflow Map
slug: workflow-map
version: 1.0.0
last_updated: "2026-10-29T18:46:00-05:00"
author: Mike Hall
classification: internal_platform_documentation
---

# Media Pipeline Workflow Map

This map connects the Rails jobs and persisted states to Google Drive, local
media tools, YouTube, the portfolio site, the cockpit, and SwiftBar. The BPMN
model is exported from the canonical flow definition with live interactive
subprocess workflows at `https://media-pipeline.localhost/panoramic/diagram`
(Parent Media Intake & Publication) and
`https://media-pipeline.localhost/panoramic/ztranscribe`
(ztranscribe BPMN Call Activity subprocess).
The Mermaid diagrams below are the quick review view.

## System boundary

```mermaid
flowchart LR
  Operator["Operator"] -->|promote, retry, metadata review| Cockpit["Rails cockpit and CLI"]
  Drive["Google Drive My Drive<br/>File Provider on-demand source"] -->|File Provider reads| Hydrate["HydrateMediaAssetJob"]
  Drive -->|identity-preserving archive move| Archive["processed/YYYY-MM"]
  Cockpit --> Rails["Rails application"]
  Scanner["ScanIntakeQueuesJob"] --> Rails
  Rails --> DB[("PostgreSQL<br/>MediaAsset status and events")]
  Rails --> Queue["Solid Queue<br/>hydrate, enrich, publish"]
  Queue --> Hydrate
  Queue --> Enrich["EnrichMediaAssetJob"]
  Queue --> Dispatch["PublishDispatchJob"]
  Queue --> Publish["PublishMediaAssetJob"]
  Hydrate --> Local["Local NVMe staging"]
  Enrich --> Local
  Publish --> Local
  Local --> Tools["ffprobe, ffmpeg, Whisper Metal,<br/>local title model and embeddings"]
  Tools --> Enrich
  Dispatch --> Quota["Quota ledger and cooldown"]
  Quota --> Publish
  Publish --> YouTube["YouTube Data API<br/>resumable video, captions, playlist"]
  Publish --> Site["just3ws.github.io<br/>canonical media metadata and transcripts"]
  DB --> Cockpit
  DB --> SwiftBar["Pipeline SwiftBar plugin"]
  Site --> SitePlugin["Site SwiftBar plugin"]
  Rails --> SitePlugin
```

`MediaAsset.status` and `MediaAssetEvent` are the application record of state.
Queue directories are a storage projection. During recovery, an asset can be
`hydrating` while its source remains in `failed/`; the original moves only
after its local staged copy passes verification.

## Asset lifecycle and decision points

```mermaid
flowchart TD
  staged["staged: operator hold"] -->|explicit promotion| hydrating["hydrating"]
  pending["pending: automatic intake"] -->|scan or hydration guard| hydrating
  failed["failed or blocked, no YouTube ID"] -->|inventory retry queues hydration| hydrating
  hydrating -->|coordinate File Provider read and atomically stage locally| verify{"size and ffprobe valid?"}
  verify -->|provider read error| deferred["defer coordinated read and retry"]
  deferred --> hydrating
  verify -->|yes| pending
  verify -->|invalid or unrecoverable error| failed
  pending -->|FIFO WIP 1| enrich["processing: enrich"]
  enrich --> title{"title has sufficient evidence?"}
  title -->|no, or local model unavailable| blocked["blocked: human title review"]
  title -->|yes or human-authored title| editorial{"editorial, consent, rights, quality, and metadata review clear?"}
  editorial -->|no| editorial_hold["blocked: editorial review"]
  editorial -->|yes| enriched["enriched: awaiting publish"]
  blocked -->|edit title and approve| editorial
  editorial_hold -->|complete passing review| enriched
  enriched --> dispatch{"quota available and publish slot free?"}
  dispatch -->|no| enriched
  dispatch -->|yes| publishing["publishing"]
  publishing -->|upload session incomplete| resume["resume same session from offset"]
  resume --> publishing
  publishing -->|upload or post-upload exception| failed
  publishing -->|session expired, outcome ambiguous| ambiguous["failed: session retained"]
  ambiguous -->|operator finds existing video| uploaded
  ambiguous -->|operator confirms no video| enriched
  publishing -->|upload response has video ID| uploaded["uploaded"]
  uploaded --> captions["upload captions if needed"]
  captions --> playlist["check playlist, insert if absent"]
  playlist --> archive["move and verify original archive master"]
  archive -->|verified| sync["sync canonical site data"]
  archive -->|root missing or move invalid| failed
  sync -->|success| processed["processed"]
  sync -->|failure| failed
```

The retry command accepts failed or blocked assets without a YouTube video ID.
It queues hydration, preserves a resumable upload session, and does not probe a
Drive placeholder directly. Assets with a YouTube video ID require publication
reconciliation, not intake retry.

## Runtime sequence

```mermaid
sequenceDiagram
  autonumber
  actor Operator
  participant Cockpit as Cockpit or CLI
  participant Rails as Rails services
  participant DB as PostgreSQL
  participant Queue as Solid Queue
  participant Drive as Google Drive File Provider
  participant NVMe as Local staging
  participant Media as ffprobe, ffmpeg, Whisper, title model
  participant YT as YouTube API
  participant Site as just3ws.github.io
participant Archive as Google Drive archive

  opt staged recording
    Operator->>Cockpit: Promote staged asset
    Cockpit->>Rails: StagingPromotionService
    Rails->>DB: staged to hydrating, record event
    Rails->>Queue: enqueue HydrateMediaAssetJob
  end
  opt pending recording discovered by poller
    Queue->>Rails: ScanIntakeQueuesJob
    Rails->>DB: register source and hydrating state
    Rails->>Queue: enqueue HydrateMediaAssetJob
  end
  opt failed source retry, no video ID
    Operator->>Cockpit: mp inventory retry ID
    Cockpit->>Rails: MediaRecoveryService.queue_hydration!
    Rails->>DB: hydrating state, preserve session URL
    Rails->>Queue: enqueue HydrateMediaAssetJob
  end
  Queue->>Rails: HydrateMediaAssetJob
  Rails->>Drive: Coordinate read of online-only source
  Drive-->>Rails: Materialize source, then grant coordinated read
  Rails->>NVMe: Atomically copy verified-size bytes into local staging
  Rails->>Media: ffprobe local staged copy
  alt verified source
    Rails->>DB: hydration complete, status pending
    Rails->>Queue: enqueue EnrichMediaAssetJob
    Queue->>Rails: EnrichMediaAssetJob
    Rails->>NVMe: Stage enrich working copy
    Rails->>Media: inspect, extract audio, transcribe, curate metadata
    Media-->>Rails: transcript, metadata, title review result
    alt title requires human review
      Rails->>DB: blocked state and review reason
    else title approved
      Rails->>DB: enriched state and metadata
      Rails->>Queue: enqueue PublishDispatchJob
      Queue->>Rails: check quota and publish WIP
      loop traverse playlist ring in priority order
        Rails->>Rails: evaluate target in ring sequence
        alt target queue has no ready candidates
          Rails->>DB: record empty playlist NOOP evaluation (absence proof)
        else ready candidate found
          Rails->>DB: select oldest candidate in target queue (intra-playlist FIFO)
          Rails->>DB: advance ring pointer and record selection
        end
      end
      Rails->>DB: claim publish job and persist state
      Queue->>Rails: PublishMediaAssetJob
      Rails->>NVMe: Stage publish working copy
      Rails->>YT: Query or resume resumable upload session
      loop while YouTube acknowledges partial upload
        YT-->>Rails: current acknowledged byte offset
        Rails->>YT: send next resumable chunk
      end
      alt upload completed
        YT-->>Rails: completed video ID
        Rails->>DB: persist video ID and clear completed session
      else session expired, HTTP 404 or 410
        YT-->>Rails: expired session, outcome ambiguous
        Rails->>DB: failed state, retain session and record ambiguity event
        Operator->>YT: inspect channel uploads in YouTube Studio
        alt matching video exists
          Operator->>Cockpit: mp reconcile upload ID --video-id VIDEO_ID
          Cockpit->>DB: attach ID, clear session, set uploaded
          Cockpit->>Queue: enqueue post-upload completion only
        else operator confirms no video exists
          Operator->>Cockpit: mp reconcile upload ID --confirm-no-video
          Cockpit->>DB: clear session and return asset to enriched
          Cockpit->>Queue: enqueue publish dispatch
        end
      end
      Rails->>YT: captions and playlist operations
      alt archive and site sync succeed
        Rails->>Archive: require root, copy master and sidecar, verify byte size, release source
        Rails->>Site: validate manifest and atomically sync asset and transcript
        Rails->>DB: processed state and lifecycle event
      else archive or site sync fails
        Rails->>DB: failed state, retain video ID and retryable source
      end
    end
  else temporary File Provider error
    Rails->>DB: keep hydrating state and record defer event
    Rails->>Queue: schedule hydration retry
  end
```

## Implementation map

| Workflow responsibility | Implementation | Persisted effect |
| --- | --- | --- |
| Detect pending sources and enforce intake WIP | `ScanIntakeQueuesJob` | Create/update asset, enter `hydrating`, enqueue hydrate |
| Promote staged sources | `StagingPromotionService` | Move source and sidecars to `hydrating/`, enter `hydrating` |
| Diagnose queues and execute intelligent recovery | `PipelineOperationsService`, `bin/mp-query`, `bin/mp-retry`, `bin/mp-resume` | Resumes upload session, dispatches enriched publish, or queues hydration |
| Retry failed or blocked source | `MediaRecoveryService.queue_hydration!` via `bin/mp inventory retry` | Enter `hydrating`, keep upload session reference, enqueue hydrate |
| Materialize and verify Drive source | `HydrateMediaAssetJob`, `MediaStaging` | Local staged copy, `ffprobe`, then `pending` or deferred/failed |
| Enrich and gate weak titles | `EnrichMediaAssetJob`, `MediaEnrichmentSteps`, `VideoTitleCurationService` | `enriched` or `blocked` with title review reason |
| Select next publication via inter-playlist round-robin FIFO | `PublishDispatchJob`, `RoundRobinPublishSelectorService`, `YoutubeQuotaService` | Evaluates targets in ring priority order, records NOOP absence proof on empty targets, selects oldest candidate (intra-playlist FIFO), enqueues one eligible asset |
| Upload and complete publication | `PublishMediaAssetJob`, `YoutubeClient` | Session URL, video ID, captions, playlist, archive, `processed` |
| Seed canonical transcription to Context Engine | `CanonicalTranscriptionEnqueueService` | Direct JSON STDIN seeding to `zdots-brain ingest-media` with local transcripts and Panoramic tuples |
| Reconcile an expired upload outcome | `YoutubeUploadReconciliationService`, `mp reconcile upload` | Operator links an existing video for completion or confirms absence before dispatching a new upload |
| Reconcile linked video and playlist state | `VideoReconciliationService`, `bin/mp reconcile videos` | Read-only report; YouTube reads are grouped in batches |
| Surface state | `PipelineStatusService`, dashboard, API, SwiftBar | Read from persisted statuses and events |

## State and persistence notes

- `staged` is a deliberate operator hold. The intake scanner searches
  `pending/`; explicit promotion starts hydration directly.
- `hydrating` is persisted before the coordinated Drive read begins. File
  Provider materializes the online-only source before the accessor copies it
  into NVMe. The completed copy replaces the staging destination atomically;
  transient provider errors defer and schedule another coordinated read.
  Verification requires a non-empty file, matching expected byte count, and
  successful `ffprobe` duration/container output before entering `pending`.
- Enrichment persists intermediate metadata and transcript updates on the
  asset. A title review failure ends in `blocked`; it does not enqueue publish.
  The enrichment job then queues the next scan.
- Publishing persists the resumable session URL before sending video bytes.
  A completed upload response persists the YouTube ID before captions,
  playlist, archive, or site synchronization. Caption completion is represented
  by an event; playlist membership is looked up before insertion.
- Quota deferral returns the asset to `enriched`. Other publish exceptions
  enter `failed`; if a video ID was already saved, retry must continue
  publication reconciliation rather than upload another video.
- Site sync now requires an available site root and valid `video_assets.yml`.
  Transcript and manifest writes are atomic, and sync errors fail publication
  while retaining the YouTube video ID for a publish-only retry.
- Public-site sync is gated by the catalog privacy value: only `public` videos
  enter the site manifest or transcript archive. Changing a video to `unlisted`,
  `private`, or an unset privacy value retracts its manifest and captions entries,
  generated caption file, and linked interview record. It removes a transcript
  dossier only when no remaining public asset references it. This does not move
  or delete the Drive master or change YouTube privacy by itself.
- Archive root, source, and copied byte size are required before the job
  releases the source or reaches `processed`. If archive verification fails,
  the asset remains retryable with its YouTube video ID.
- If a saved YouTube upload session returns 404/410, the client retains the
  session URL and fails closed with an ambiguous-outcome error. It does not
  create a new session. Run `mp reconcile upload <ID> --video-id <VIDEO_ID>`
  after finding the upload, or `mp reconcile upload <ID> --confirm-no-video`
  only after confirming no video exists. The second form queues a future upload.
  Reconciliation only accepts assets with the persisted
  `upload_outcome_ambiguous` event; existing video IDs already assigned locally
  are rejected.

## Failure paths and safety rules

- File Provider online-only status is normal. A coordinated read starts
  on-demand materialization when work begins; do not require a Finder pin for
  ordinary flow. Heartbeats identify a long provider wait separately from a
  worker with no activity.
- A resumable upload offset means continue that session. Inspect each asset's
  persisted session and remote identity before retrying; session expiry alone
  does not prove that YouTube created no video.
- Sparse transcripts or unavailable local title inference must block
  publication for human title review. The test fixture is not a substitute for
  editorial approval of real recordings.
- This workflow deliberately serializes active hydration, enrichment, and
  publication. Correct state and resumability take priority over throughput.

## Small fixture and safe checks

The synthetic fixture is [`spec/fixtures/media/pipeline-smoke-test.mp4`](../spec/fixtures/media/pipeline-smoke-test.mp4).
It is 377 KB, 24.8 seconds long, and outside watched media intake roots. It
contains synthetic speech and video, and the focused hydration spec verifies it
with the same `ffprobe` gate used by the pipeline. No YouTube call is made by
that spec.

```sh
ffprobe -v error -show_entries format=duration,size,format_name -of json spec/fixtures/media/pipeline-smoke-test.mp4
bundle exec rspec spec/jobs/hydrate_media_asset_job_spec.rb
```

Both checks are local and do not enqueue jobs, access YouTube, or modify an
asset. Exercise queue transitions with the test database and job specs. Never
put the fixture in a watched production intake directory.

## Operator cancellation and interruption

The cancel/restore, active cancellation checkpoint, worker signal, and recovery
paths are implemented. The v2 Panoramic contract records cancellation,
interruption, and duplicate intake as separate outcomes.

```mermaid
flowchart LR
  idle[Unpublished idle asset] -->|explicit operator cancel| canceled[Canceled: source and history retained]
  canceled -->|explicit restore| prior[Recorded previous state]
  active[Active worker] -->|SIGTERM or SIGINT| shutdown[Worker shutdown contract]
  shutdown --> recovery[Recoverable interrupted execution]
  recovery -->|explicit recovery and upload reconciliation when needed| idle
```

POSIX SIGTERM and SIGINT belong to the worker supervisor. Do not equate
shutdown with operator intent to discard a recording. SIGKILL cannot run
cleanup handlers, so restart recovery must inspect durable state and retained
YouTube upload sessions before retrying.

### Verified supervisor signal ownership

Solid Queue's standalone supervisor registers TERM, INT, and QUIT handlers.
TERM/INT stop claims and terminate gracefully; QUIT terminates immediately.
ApplicationJob re-raises SignalException after labeling its job log interrupted,
so an interrupted execution is not logged as completed by its ensure block.
Dedicated test supervisors passed TERM/INT shutdown and launchd restart with an
in-flight job completing its cleanup. SIGKILL cannot be handled, so recovery
uses durable job failure evidence and saved upload sessions before retrying.

## Duplicate intake and deliberate reprocessing

Hydration computes SHA-256 from its verified working copy before enrichment.
The unique canonical digest identifies byte-identical copies even when a phone
changes the filename. A duplicate row retains its source and links to its
canonical asset; queued work and upload stop. A same-size legacy asset without
a digest causes an identity-review hold, never an automatic duplicate claim.
Do not bulk-download online-only archives to populate fingerprints.

Use the asset detail actions to reprocess metadata or retranscribe explicitly.
They retain any YouTube ID and session; ordinary publication completion reuses
that ID. These actions do not authorize creation of another remote video.
Canceled assets must be restored first; duplicate assets link to the original
for reprocessing. Existing edited or re-encoded copies require operator review
because SHA-256 recognizes identical bytes, not perceptual similarity.

An operator can resolve a reviewed duplicate from its asset detail page by
selecting a canonical asset in the same target. For a linked YouTube video,
the action requires YouTube to confirm private visibility before the record is
marked duplicate. It then links the canonical asset, clears evergreen status,
records an operator event and Panoramic checkpoint, and retracts the video
from public site surfaces. The Drive source and YouTube video remain available
for later pruning. This action does not delete either copy.

```mermaid
flowchart LR
  hydrated[Verified working copy] --> hash[Content SHA-256]
  hash -->|known digest| duplicate[Duplicate: original link retained]
  hash -->|same-size unverified legacy source| review[Identity review hold]
  hash -->|new identity| enrich[Enrich and publish]
  original[Canonical asset] -->|explicit metadata or transcription action| reprocess[New run; preserve YouTube ID]
```

### Active cancellation

Cancel during hydration, enrichment or publication records a durable request.
It does not send a process signal. Jobs stop at their next safe boundary;
existing working-copy and lock cleanup still runs. A remote ID or resumable
session routes to an explicit reconciliation hold rather than guessing that
no upload happened. Quota recovery cannot release that hold.
