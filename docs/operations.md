---
title: Media Pipeline Operations & Runbooks
slug: operations
version: 1.0.0
last_updated: "2026-11-06T22:23:45Z"
services:
  launchd_label: com.just3ws.media-pipeline
  nginx_vhost: /opt/homebrew/etc/nginx/servers/media-pipeline.conf
  media_pipeline_swiftbar: bin/just3ws-media-pipeline-swiftbar
  site_swiftbar: ../just3ws.github.io/bin/just3ws-site-swiftbar
  backup_schedule: "daily at 3:00 AM CT"
---

# Media Pipeline Operations & Runbooks

Operational procedures, health monitoring, redress mechanisms, and service administration.

## Finding a source recording

The media asset detail page shows the source's last known location and provides
**Show in Finder**. The action opens the recorded file when it is still there;
if it has moved or been removed, it opens the nearest existing folder under
configured media storage and reports that the location may be stale. An
online-only Google Drive placeholder is revealed without downloading it; open
or preview it in Finder to request materialization.

## Service Administration

### Moving recordings from staged to pending

`staged/` is an operator hold and is not scanned for automatic processing.
Wait for an upload to finish before moving it into the selected series'
`pending/` directory. Move matching metadata sidecars with the recording.

Direct filesystem moves enter this sequence:

1. The pending scan samples file size and modification time. Changing or empty
   files are deferred. Settled corrupt local files use the quarantine path.
2. Only new, staged, or pending assets are eligible. Existing uploads, completed
   recordings, duplicates, cancellation requests, and review holds are preserved.
3. Hydration coordinates File Provider materialization and checks expected byte
   size and container readability before any transcription.
4. SHA-256 identity registration stops confirmed duplicates before enrichment.
   Unavailable legacy masters that cannot be distinguished safely produce an
   identity-review hold. Matching filename and byte size alone are insufficient.
   Sources and archive masters are retained.
5. ztranscribe produces transcript text and WebVTT. Sparse or ambiguous title
   evidence is held for review before publication; otherwise the recording enters
   the enriched buffer and the existing publication gates apply.

The cockpit's Pending column lists catalog records whose lifecycle status is
`pending`; it is not a raw directory listing. The scanner claims eligible files
from `pending/` and moves them to `hydrating/` as soon as a work slot is free.
If a file already matches a catalog record in another state (for example,
`processed`), the scanner skips it to avoid duplicate work. A leftover copy in
`pending/` therefore does not create a second Pending record; reconcile it
against the existing asset before moving or reprocessing it.

The directory selects the series. Archetype and mindfulness classifications
provide review information after transcription; they do not automatically
reassign the series or establish a new publication hold. Moving a file is not
an instruction to override an existing editorial hold.

New assets also require an editorial review before publication. On the asset
detail page, record whether the clip is complete or intentionally short, review
participant consent, third-party rights, sensitive content, and metadata, and
write a concise rationale. An incomplete capture, uncertain consent or rights,
or a required edit stays blocked. See [Editorial and publication review](editorial-policy.md)
for the disposition definitions. Existing records created before this gate was
installed are grandfathered and are not labeled as reviewed.

File stability sampling is not a guarantee that an uploader has finished. Keep
recordings in `staged/` until their transfer is complete. Scanning does not read
or hydrate archived cloud masters just to compare their names.

### Health and Video Reconciliation

Run these read-only checks before recording, publishing, or investigating a queue alert:

```bash
mp service status
mp service doctor
mp status --check --stale-after 300
mp query --summary
mp query --failed
mp query --blocked
mp reconcile videos
mp recover source 290 --verify
mp titles review --target ramblin-amblin
mp titles reconcile --target ramblin-amblin
```

`mp service status` reports launchd, port binding, and the local `/up` endpoint. It bypasses configured HTTP proxies for loopback requests. `mp service doctor` checks host dependencies, intake roots, and live web/queue health. `mp status` reports web health separately from queue state and flags stale or repeatedly deferred in-flight assets. Failed assets are review work, not evidence that Puma is down.

### Queue Queries and Intelligent Recovery CLI

The pipeline provides dedicated domain commands for diagnosing issues and recovering assets:

```bash
# Query complete queue state, worker health, and detailed failure/blocked breakdowns
mp query
mp queue

# Targeted queue inspection
mp query --summary     # Quick counts across all lifecycle lanes
mp query --failed      # List failed assets, root causes, and recommended recovery
mp query --blocked     # List blocked assets (title reviews, duplicate conflicts, quota)
mp query --workers     # List active Solid Queue workers and lane subscriptions
mp query --json        # Output full diagnostic telemetry as machine-readable JSON

# Intelligently retry or resume assets
mp retry <ASSET_ID>    # Automatically selects optimal strategy:
                       # 1. Resumes interrupted YouTube upload if session URL exists
                       # 2. Enqueues publication if asset was already enriched
                       # 3. Queues on-demand hydration if raw intake failed
mp retry 408           # Resumes publication for asset 408 without re-transcribing
mp retry 330 --force   # Force retry past title-review or content-identity holds
mp retry --all-failed  # Batch retry all failed assets using optimal strategies

# Resume paused queues and dispatch publication
mp resume              # Resumes Solid Queue lanes and enqueues PublishDispatchJob
```

Mandatory editorial publication review remains required; `--force` cannot bypass
that gate. Complete the review on the asset page before publication can proceed.

To compare local records against YouTube and configured active/vault playlists, run:

```bash
mp reconcile videos --youtube
```

This performs YouTube API reads and consumes quota. The command is report-only: it does not update metadata, change privacy, upload videos, or modify playlist membership. Same-title groups are candidates for review, not proof of duplicate content.

If a saved resumable upload session expires, the publish job fails closed and retains the session URL. Do not use `mp inventory retry` for this case. First inspect YouTube Studio's channel uploads to determine whether the video exists. Then resolve exactly one asset:

```bash
# Existing video found: attach it and continue without starting another upload.
mp reconcile upload <ID> --video-id <YOUTUBE_VIDEO_ID>

# No video found after checking YouTube Studio: allow a future upload attempt.
mp reconcile upload <ID> --confirm-no-video
```

The command itself makes no YouTube API call. The first form queues only post-upload completion. The second form clears the saved session and queues publication, which can upload a new video. The explicit confirmation is the duplicate-prevention gate.

### Correcting media in an already-published video

YouTube does not allow replacing the media bytes behind a video ID. For a
media correction, `YoutubeMediaCorrectionService.queue_republication!` checks
that the asset is public, processed, review-cleared, and has no active upload
session. It preserves the source and old video ID in an audit event, queues a
new upload through the normal publication lane, and re-uploads captions and
playlist membership for the new ID. After the corrected upload succeeds,
`CanonicalSupersedeService` marks the prior video unlisted and adds a pointer to
the corrected video. The previous public version stays available until the
replacement is successfully published.

When an operator cancellation is waiting on an ambiguous upload, the same
commands resolve the remote outcome without releasing the asset back to work:
attaching a verified video completes cancellation while retaining its YouTube
ID; confirming no video clears the session and completes cancellation without
dispatching publication. The Drive source remains in place in both cases.

### Worker exit during a YouTube upload

A worker process can exit during any lane. TERM and INT let Solid Queue finish
in-flight work and run cleanup. Forced termination can leave the asset in its
last active state. The asset page offers **Recover interrupted work** only as
a request; it verifies that no lane job still owns the asset and that durable
interruption or failed-execution evidence exists. It preserves the source and
enqueues the appropriate lane. Interrupted publication without a saved video
ID is held for remote reconciliation instead of being uploaded again.

1. Open the asset page and Mission Control Jobs (`/jobs`). Confirm there is no
   active job for the asset. Use **Recover interrupted work**. For a saved
   resumable session, recovery retains that session and resumes its acknowledged
   offset. For uncertain publication without a video ID, it creates a blocked
   reconciliation hold.
2. For a blocked interruption hold, inspect YouTube Studio. Use
   `mp reconcile upload <ID> --video-id <YOUTUBE_VIDEO_ID>` after finding the
   uploaded video, or `--confirm-no-video` only after verifying no video exists.
   This is the same explicit duplicate-prevention gate used for expired sessions.

   A long transfer can outlast the OAuth access token. If the upload
   returns a video ID but a later caption or publication call fails with 401,
   the video is already uploaded. Keep the saved video ID; retry the same
   `PublishMediaAssetJob` for the failed asset after confirming there is no
   active job. The job resumes post-upload work from that ID and does not
   upload the video again.

Do not reset the asset to `enriched` or clear the session merely because
YouTube Studio does not show a completed video. The saved session is the safe
resume point; clearing it before the remote outcome is resolved can start a
second upload.

For a streamed Google Drive source, `mp recover source <ID> --verify` reports provider state and integrity without downloading it. An `online_only` result is normal for an on-demand Drive source. For a failed or blocked asset, `mp inventory retry <ID>` queues the hydration lane, which copies the source to local staging, checks size and container integrity, and resumes processing. Use Finder's **Available offline** only as a fallback when on-demand reads keep deferring. Active, uploaded, and processed assets must not be requeued.

The asset detail and status output distinguish content SHA-256 identity from
local residency and the local device/inode pair. The local pair may change when
File Provider materializes or replaces a placeholder; it is not the Drive
identity. A disposable file was moved between the actual Drive-backed source
and archive folders, and Apple's File Provider API returned the same
domain-scoped item identifier before and after. This confirms identity for that
same-volume move. It does not claim a Google Drive API object ID or guarantee
cross-volume moves; unsupported filesystem renames still fail closed.

Review generated Ramblin' & Amblin' title candidates with the on-device Apple Foundation Model through Apfel, falling back to the configured local language model, using `mp titles review --target ramblin-amblin`. Titles use `Topic | Series | Mon D, YYYY`; camera timestamps supply the recording date when `recorded_at` is missing. Review mode is read-only. `--apply` saves supported local titles and holds weak or sparse candidates for human review. Already curated titles and existing review holds are preserved. Add `--push` to propagate title-only updates to existing YouTube videos while retaining other remote snippet fields; this consumes quota. Sparse or ambiguous speech requires human context before publication.

Use `mp titles reconcile --target ramblin-amblin` to compare approved local titles with YouTube. It reads titles in batches, skips in-flight assets and human-review holds, and is read-only by default. Add `--apply` to repair only confirmed title drift; it checks quota for every required write before making the first update and preserves remote description, tags, category, and language fields.

### Publication batch preflight

`PublishDispatchJob` uses `RoundRobinPublishSelectorService` across configured
production targets in ring priority order, selecting the oldest
`MediaAsset.publish_ready` candidate within the winning target queue ordered by
`recorded_at`, then `created_at`. It does not know which assets a user meant
by a named batch. The intake queue's filesystem order is a separate process.

Before dispatching, resuming, or describing a user-directed batch, inspect the
full enriched lane in the operations cockpit. For an exact read-only listing,
run this from the media-pipeline repository:

```bash
RAILS_ENV=development bundle exec rails runner '
MediaAsset.publish_ready.each do |asset|
  review = asset.sidecar_data.to_h.dig("title_review").to_h
  puts [asset.id, asset.recorded_at&.iso8601, asset.media_target&.slug,
        review["status"] || "missing", review["approved_by"].present?].join("\t")
end
'
```

Interpret the title states precisely:

- `approved` records a human title approval for that asset.
- `generated` means the title passed automatic curation. It is not human
  approval, and it is still eligible under the current publisher.
- `review_required` is a hold. The publisher must not continue until a human
  approves a usable title.
- New assets must also have a passing editorial review. Its consent, rights,
  quality, sensitive-content, metadata, decision, and rationale are stored as a
  separate record and audited in asset events.
- `enriched` alone makes an asset eligible for the global dispatch selector.

Approval of a named group applies only to those asset IDs. If the global FIFO
list contains earlier assets outside the requested group, do not treat the
request as approval for those assets. Report the ordered candidates and ask
whether the user means the named group or the whole global queue before
dispatching more work. If an out-of-scope item is already active, do not kill
or reset it. The operations pause control stops future queue claims across the
hydrate, enrich, and publish lanes; it does not cancel claimed work.

### Publication and transcript completion

`processed` means the publication job completed its required upload or
resumption, applicable caption and playlist steps, archive, and site sync.
Canonical transcript registration is attempted separately near the end of
that job. A failed registration records
`canonical_transcription_enqueue_failed`, but the asset still becomes
`processed`. Check for
`canonical_transcription_submitted` or `canonical_transcription_enqueue_failed`
before reporting knowledgebase ingestion as complete.

The enqueue event stores a result such as `failed_exit_1`, not the child
process's stderr. That code does not identify the cause. Do not state that a
failure is caused by cookies, bot checks, network access, or video visibility
unless separate evidence confirms it. Do not retry the YouTube publish job for
an asset already marked processed. Diagnose or retry canonical ingestion
through its own workflow, and do not read cookie files or browser credential
stores into logs or agent context.

### Local storage release check

Publication moves the master into the Google Drive archive path. That move
does not by itself prove macOS has released the local file data. Check the
available space and File Provider residency after publication before claiming
that local storage was reclaimed:

```bash
df -h "$HOME/Movies"
ls -lO "$HOME/ai/media-pipeline/<channel>/<target>/processed"
```

On macOS, `dataless` in the file flags indicates an online-only placeholder.
Files without that flag may still use local space even when they are in the
cloud archive folder. Do not manually delete queued, failed, blocked, or
processed masters to recover space. Confirm the cloud copy and use Google
Drive's supported on-demand controls before removing any local data. Before a
new staging copy, the worker reserves the source size plus the configured 10
GiB processing safety floor. The recording operator must also leave room for
the planned OBS capture. Check free space again as processed files return to
online-only residency.

### Launchd Daemon

The application is managed as a user LaunchAgent:

```bash
# Check service status
launchctl list | grep com.just3ws.media-pipeline

# Restart Puma and Solid Queue with a graceful SIGTERM
mp service restart

# Unload / stop service
launchctl bootout gui/$(id -u)/com.just3ws.media-pipeline
```

### Nginx Vhost

Nginx proxies `media-pipeline.localhost` to `127.0.0.1:32000` with HTTP/2 and TLS:

The same vhost source also declares `media-pipeline.lan.just3ws.com` for
trusted-LAN access. Add a local DNS A record for that hostname pointing to this
Mac. The Puma backend remains bound to loopback; Nginx is the LAN entrypoint.
Install the project-owned file and then activate its certificate and vhost:

```bash
cp config/nginx/media-pipeline.conf /opt/homebrew/etc/nginx/servers/media-pipeline.conf
nginx-regen-certs
```

`nginx-regen-certs` validates the complete Nginx configuration, includes all
served names in the local certificate, and reloads Nginx. It requires operator
sudo authentication.

## Failure Redress

### 1. YouTube Quota Cooldown

When either YouTube quota bucket is exhausted (10,000 other-endpoint units or
100 video insert calls per day):

- Assets in the publish lane defer safely back to the `enriched` buffer (legacy records in `blocked` are drained by `YoutubeQuotaService.unblock_expired_assets!`).
- Local `ztranscribe` enrichment continues independently without calling YouTube.
- Publication pauses until daily quota reset (2:00 AM CT / 00:00 PT) and resumes automatically once quota resets.

### 2. Retrying Failed Jobs

If a Solid Queue job itself is marked failed:

1. Open the Mission Control web cockpit at `https://media-pipeline.localhost/jobs/failed`.
2. Review the full stack trace and error message.
3. Confirm the asset state, active execution, and any saved YouTube upload
   session before retrying. A publish retry can resume a saved session or
   continue from an uploaded video ID. Do not retry a processed asset.
4. Click "Retry" only after confirming the failed job is safe to repeat, or
   "Discard" only when the job is no longer needed.

A processed asset with `canonical_transcription_enqueue_failed` is not a
failed Solid Queue job. Mission Control retry does not repair that enqueue.
Use the separate canonical transcription workflow described above.

## Database Backups

Database backups run automatically every day at 3:00 AM CT via Solid Queue.
To trigger an immediate backup:

```bash
mp backup
```

To list existing backups:

```bash
mp backup --list
```

Backups are stored at `storage/backups/<environment>_<timestamp>.<format>.gz`:
PostgreSQL uses `.sql.gz`; legacy SQLite backups use `.sqlite3.gz`. The list
command includes both formats. PostgreSQL dumps stream to a private temporary
file and are installed only after `pg_dump` succeeds. The system retains the
10 most recent backups per environment and format.

`mp service doctor` checks that the active Rails environment has a gzip-valid
backup no older than 36 hours. For a restore drill, restore a snapshot into a
new, isolated database and verify its schema and expected records before using
it for recovery; never test by overwriting the active database. These snapshots
are stored on the same machine and do not protect against loss of its data
volume. Disaster recovery still needs a separately encrypted backup target
and a tested copy/restore path.

## Panoramic View operations

Panoramic View is permanent process instrumentation. Ordinary eligible runs
emit the same versioned evidence envelope as synthetic control runs. Keep the
cohorts separate when reviewing operating ranges.

Read run and journey evidence without starting processing work:

```bash
mp panoramic runs 20
mp panoramic journey <journey-uuid>
mp panoramic compare <baseline-run-uuid> <candidate-run-uuid>
mp panoramic calibrate media-publication --flow media-publication.v3 --class operational
```

Calibration reports sample counts alongside checkpoint and path distributions.
Wait for representative operating samples before setting numeric SLO targets.
`mp panoramic evaluate-slos` persists policy-window results; review the policy
file before enabling Alert rules. External Alert delivery is not configured.

The Context Engine aggregate endpoint is versioned at
`GET /api/v1/panoramic/observations`; it returns bounded aggregate checkpoint
statistics, not source content. After deploying route changes, reload the app
through its authorized lifecycle and confirm the endpoint is reachable before
relying on cross-system stage measurements.

## Post-Stream Studio Workbench Workflow (Enrich, Sync Metadata, Archive & Evict)

When you livestream via OBS to YouTube and also save a local recording, you can
run the local recording through `media-pipeline` to generate transcripts,
captions, tightened titles/descriptions, and `pgvector` embeddings, update the
existing YouTube broadcast in place (without re-uploading the video), archive the
master to Google Drive, and evict the local NVMe bytes.

### 1. Before Streaming: Verify Stream Key & Broadcast Binding

OBS sends video to whichever YouTube broadcast is bound to its configured stream
key. Before going live:

```bash
bin/mp-live list
```

- Confirm which stream key OBS is using (`Default stream key` vs. `Staging & Testing Stream Key`).
- Create and bind a dedicated broadcast for the session rather than reusing an older scheduled broadcast, and enable auto-stop in YouTube Studio if you want YouTube to end the broadcast automatically when OBS disconnects.

### 2. After Streaming: Stage Recording with `video_id` Sidecar

1. Ensure the broadcast has transitioned to `complete` in YouTube Studio (click **End Stream** if `enableAutoStop` was `false`).
2. Move the OBS recording from `~/Movies/` into `studio-workbench/staged/`:

```bash
STAGED="$HOME/ai/media-pipeline/just3ws-mike/studio-workbench/staged"
mv "$HOME/Movies/<recording>.mov" "$STAGED/<slug>.mov"
```

3. Create a matching `<slug>.yml` sidecar in the same `staged/` directory:

```yaml
video_id: "<YOUTUBE_VIDEO_ID>"
sync_metadata: true
recorded_at: "YYYY-MM-DDTHH:MM:SSZ"
```

4. Promote the staged file from the Cockpit (**Staged** tab) or via `StagingPromotionService.promote`.

### 3. Automated Pipeline Behavior

- **Enrichment (`EnrichMediaAssetJob`)**: Binds `sidecar_data["video_id"]` onto `asset.video_id`, runs audio DSP and `ztranscribe` STT, curates a tightened title/description/tags, grades A/V quality, and indexes `pgvector` chunks (`media_asset_chunks`).
- **Editorial Review**: Because `studio-workbench` requires editorial review, inspect the generated title, description, and captions at `/media_assets/<id>` and clear the hold when ready.
- **Publish & Evict (`PublishMediaAssetJob`)**: Because `asset.video_id` is already present, `upload_required` is `false` (no duplicate video upload and 0 video insert calls). With `sync_metadata: true`, `YoutubeTitleSyncService` updates the YouTube title, description, tags, and `defaultAudioLanguage`, uploads WebVTT captions, assigns the `studio-workbench` playlist, mirrors the original recording to `processed/YYYY-MM/` on Google Drive, and evicts local NVMe bytes.
