---
title: Media Pipeline Operations & Runbooks
slug: operations
version: 1.0.0
last_updated: "2026-11-02T15:15:00Z"
services:
  launchd_label: com.just3ws.media-pipeline
  nginx_vhost: /opt/homebrew/etc/nginx/servers/media-pipeline.conf
  media_pipeline_swiftbar: bin/just3ws-media-pipeline-swiftbar
  site_swiftbar: ../just3ws.github.io/bin/just3ws-site-swiftbar
  backup_schedule: "daily at 3:00 AM CT"
---

# Media Pipeline Operations & Runbooks

Operational procedures, health monitoring, redress mechanisms, and service administration.

## Service Administration

### Health and Video Reconciliation

Run these read-only checks before recording, publishing, or investigating a queue alert:

```bash
mp service status
mp service doctor
mp status --check --stale-after 300
mp reconcile videos
mp recover source 290 --verify
mp titles review --target ramblin-amblin
mp titles reconcile --target ramblin-amblin
```

`mp service status` reports launchd, port binding, and the local `/up` endpoint. It bypasses configured HTTP proxies for loopback requests. `mp service doctor` checks host dependencies, intake roots, and live web/queue health. `mp status` reports web health separately from queue state and flags stale or repeatedly deferred in-flight assets. Failed assets are review work, not evidence that Puma is down.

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

- Assets transition to the `blocked` state.
- Solid Queue pauses automatic processing until daily quota reset (2:00 AM CT / 00:00 PT).
- Blocked assets resume automatically once quota resets.

### 2. Retrying Failed Jobs

If a video upload or transcription encounters an unexpected failure:

1. Open the Mission Control web cockpit at `https://media-pipeline.localhost/jobs/failed`.
2. Review the full stack trace and error message.
3. Click "Retry" to re-enqueue the job, or "Discard" to purge.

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

Backups are stored at `storage/backups/<environment>_<timestamp>.sqlite3.gz`.
The system retains the 10 most recent backups and automatically prunes older files.

## Panoramic View operations

Panoramic View is permanent process instrumentation. Ordinary eligible runs
emit the same versioned evidence envelope as synthetic control runs. Keep the
cohorts separate when reviewing operating ranges.

Read run and journey evidence without starting processing work:

```bash
mp panoramic runs 20
mp panoramic journey <journey-uuid>
mp panoramic compare <baseline-run-uuid> <candidate-run-uuid>
mp panoramic calibrate media-publication --flow media-publication.v1 --class operational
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
