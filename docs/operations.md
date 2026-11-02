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

### Worker exit during a YouTube upload

A worker process can exit while transferring a resumable upload. Solid Queue may
record `SolidQueue::Processes::ProcessExitError` with no job backtrace. Because
the job did not reach its own exception handler, the asset can remain
`publishing`, its video ID can remain blank, and the resumable session URL can
remain saved. This differs from the normal expired-session path: the asset may
not yet have an `upload_outcome_ambiguous` event, so `mp reconcile upload` will
reject it until a resumed job records that event.

1. Open the asset page and Mission Control Jobs (`/jobs`). Confirm the asset
   has no video ID, the last asset event is `publishing_started` (with no later
   `uploaded_to_youtube` event), and the associated publish job failed because
   its worker exited. Check that no other publish job for this asset is active.
   A failed web health check is a separate issue; `mp service status` checks
   whether the app is reachable.
2. Inspect the channel's uploads in YouTube Studio. Do not print, copy, clear,
   or replace the saved session URL. Do not use `mp inventory retry`, the
   dashboard's generic requeue action, or `mp reconcile upload` yet. Those
   actions either target a different lane or require a recorded ambiguous
   outcome.
3. If the asset is still `publishing` and there is no active publish job,
   enqueue the same publication job for the asset. It will query the saved
   session's acknowledged offset and continue that session instead of
   initiating a new upload:

   ```bash
   bin/rails runner 'asset = MediaAsset.find(ASSET_ID); abort "Asset is not a resumable in-flight upload" unless asset.publishing? && asset.video_id.blank? && asset.youtube_upload_session_url.present?; PublishMediaAssetJob.perform_later(asset.id) or abort "Job was not enqueued"'
   ```

   Replace `ASSET_ID` with the numeric asset ID. Run this from the
   media-pipeline repository, after checking Mission Control for an active
   job. This command only enqueues work; the publication worker makes the
   YouTube request.
4. A connection error may be caught by the job and move the asset to `failed`
   while retaining the session. The configured automatic retry can then skip
   the asset because failed assets without a video ID are normally ineligible.
   If the asset has no video ID, still has its session, has no
   `uploaded_to_youtube` event, and has no active publish job, restore the
   in-flight status and enqueue that same session with this guarded command:

   ```bash
   bin/rails runner 'asset = MediaAsset.find(ASSET_ID); abort "Asset is not a failed resumable upload" unless asset.failed? && asset.video_id.blank? && asset.youtube_upload_session_url.present? && !asset.media_asset_events.exists?(event_type: "uploaded_to_youtube"); active = SolidQueue::ClaimedExecution.includes(:job).any? { |execution| job = execution.job; job.class_name == "PublishMediaAssetJob" && job.arguments["arguments"] == [asset.id] }; abort "An active publish job already exists" if active; asset.update!(status: :publishing, error_message: nil, error_context: nil); asset.record_event!("resumable_upload_retry_queued", from_status: "failed", to_status: "publishing", details: { "session_retained" => true }); job = PublishMediaAssetJob.perform_later(asset.id); abort "Job was not enqueued" unless job; puts "Enqueued resumable publication job #{job.job_id}."'
   ```

   Replace `ASSET_ID` with the numeric asset ID. This repair does not clear or
   replace the session URL; the next job checks YouTube's acknowledged offset.
5. Watch the asset and job. If the session is still valid, the worker resumes
   it and saves the returned video ID before continuing captions, playlist,
   archive, and site work. If YouTube reports that the session expired, the
   worker fails closed, retains the session, and records
   `upload_outcome_ambiguous`. Then use YouTube Studio to verify the outcome
   and follow the `mp reconcile upload` procedure above: attach a verified
   existing video, or use `--confirm-no-video` only after confirming no video
   exists.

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
