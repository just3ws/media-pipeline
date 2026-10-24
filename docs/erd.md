---
title: Media Pipeline Entity-Relationship Diagram & State Lifecycle
slug: erd
version: 1.0.0
last_updated: "2026-10-24T09:15:00-05:00"
schema_version: 2026_10_24_130310
models:
  - MediaTarget
  - MediaAsset
state_machine:
  gem: aasm
  column: status
  initial: pending
  states: [staged, pending, processing, uploaded, processed, failed, blocked]
---

# Media Pipeline Entity-Relationship Diagram

This diagram visualizes the core domain models and background job orchestration schema.

```mermaid
erDiagram
    direction TB
    MediaTarget ||--o{ MediaAsset : "tracks"

    MediaTarget {
        string slug PK
        string playlist_id
        string series_name
        string archetype
        string default_privacy
        string category_id
        boolean ephemerality_enabled
        string vault_playlist_id
        json tags
        text description_template
    }

    MediaAsset {
        integer id PK
        integer media_target_id FK
        string filename
        string file_path
        integer file_size_bytes
        string status
        string title
        text description
        json tags
        string privacy
        string video_id
        string youtube_playlist_id
        text error_message
        text error_context
        json sidecar_data
        text transcript_text
        text transcript_vtt
    }
```

## State Machine Lifecycle

```mermaid
stateDiagram-v2
    [*] --> staged
    [*] --> pending: Ingress
    staged --> pending: Queue for Ingest
    pending --> processing: Worker Claim
    processing --> uploaded: Video Upload Complete
    uploaded --> processed: Metadata & Playlist Set
    processing --> processed: Fast Path Complete
    processing --> blocked: YouTube Quota Cooldown
    processing --> failed: Unrecoverable Error
    blocked --> pending: Daily Quota Reset
    failed --> pending: Manual Redress
    processed --> [*]
```
