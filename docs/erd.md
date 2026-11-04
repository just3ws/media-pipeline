---
title: Media Pipeline Entity-Relationship Diagram & State Lifecycle
slug: erd
version: 1.1.0
last_updated: "2026-10-26T09:00:00-05:00"
schema_version: 2026_10_26_133259
models:
  - MediaTarget
  - MediaAsset
  - MediaAssetChunk
  - MediaAssetEvent
  - MediaAssetVersion
  - Ahoy::Visit
  - Ahoy::Event
state_machine:
  gem: aasm
  column: status
  initial: pending
  states: [staged, pending, processing, uploaded, processed, failed, blocked]
---

# Media Pipeline Entity-Relationship Diagram

This diagram visualizes the core domain models, vector search chunks, event audit logs, and background job orchestration schema.

```mermaid
erDiagram
    direction TB
    MediaTarget ||--o{ MediaAsset : "tracks"
    MediaAsset ||--o{ MediaAssetChunk : "segments"
    MediaAsset ||--o{ MediaAssetEvent : "audits"
    MediaAsset ||--o{ MediaAssetVersion : "revisions"
    "Ahoy::Visit" ||--o{ "Ahoy::Event" : "captures"

    MediaTarget {
        string slug PK
        string playlist_id
        string series_name
        string archetype
        string default_privacy
        string category_id
        string default_audio_language
        boolean ephemerality_enabled
        string vault_playlist_id
        json tags
        text description_template
        integer media_assets_count
    }

    MediaAsset {
        integer id PK
        integer media_target_id FK
        string filename
        string file_path
        bigint file_size_bytes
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

    MediaAssetChunk {
        integer id PK
        bigint media_asset_id FK
        integer chunk_index
        float start_seconds
        float end_seconds
        text content
        vector embedding_768
        tsvector search_vector
    }

    MediaAssetEvent {
        integer id PK
        integer media_asset_id FK
        string event_type
        string from_status
        string to_status
        integer duration_ms
        json details
    }

    MediaAssetVersion {
        integer id PK
        integer media_asset_id FK
        string title
        text description
        json tags
        string privacy
        string source
    }

    "Ahoy::Visit" {
        string visit_token PK
        string visitor_token
        string ip
        text user_agent
        text referrer
        text landing_page
        string browser
        string os
        string device_type
    }

    "Ahoy::Event" {
        integer id PK
        integer visit_id FK
        integer user_id
        string name
        text properties
        datetime time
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
