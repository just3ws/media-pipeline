---
title: Media Pipeline Operations & Runbooks
slug: operations
version: 1.0.0
last_updated: "2026-10-29T15:51:00-05:00"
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

For a streamed Google Drive source, `mp recover source <ID> --verify` reports provider state and integrity without downloading it. An `online_only` result is normal for an on-demand Drive source. For a failed or blocked asset, `mp inventory retry <ID>` queues the hydration lane, which copies the source to local staging, checks size and container integrity, and resumes processing. Use Finder's **Available offline** only as a fallback when on-demand reads keep deferring. Active, uploaded, and processed assets must not be requeued.

Review generated Ramblin' & Amblin' title candidates with the on-device Apple Foundation Model through Apfel, falling back to the configured local language model, using `mp titles review --target ramblin-amblin`. Titles use `Topic | Series | Mon D, YYYY`; camera timestamps supply the recording date when `recorded_at` is missing. Review mode is read-only. `--apply` saves supported local titles and holds weak or sparse candidates for human review. Already curated titles and existing review holds are preserved. Add `--push` to propagate title-only updates to existing YouTube videos while retaining other remote snippet fields; this consumes quota. Sparse or ambiguous speech requires human context before publication.

Use `mp titles reconcile --target ramblin-amblin` to compare approved local titles with YouTube. It reads titles in batches, skips in-flight assets and human-review holds, and is read-only by default. Add `--apply` to repair only confirmed title drift; it checks quota for every required write before making the first update and preserves remote description, tags, category, and language fields.

### Launchd Daemon

The application is managed as a user LaunchAgent:

```bash
# Check service status
launchctl list | grep com.just3ws.media-pipeline

# Restart Puma server
launchctl kickstart -k gui/$(id -u)/com.just3ws.media-pipeline

# Unload / stop service
launchctl bootout gui/$(id -u)/com.just3ws.media-pipeline
```

### Nginx Vhost

Nginx proxies `media-pipeline.localhost` to `127.0.0.1:32000` with HTTP/2 and TLS:

```bash
# Test nginx configuration
sudo nginx -t

# Reload nginx
sudo nginx -s reload
```

## Failure Redress

### 1. YouTube Quota Cooldown

When YouTube API daily upload quota (10,000 units) is exhausted:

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
