---
title: Media Pipeline Operations & Runbooks
slug: operations
version: 1.0.0
last_updated: "2026-10-24T09:15:00-05:00"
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
