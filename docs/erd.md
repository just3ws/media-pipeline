---
title: Media Pipeline Entity-Relationship Diagram & State Lifecycle
slug: erd
version: 1.2.0
last_updated: "2026-11-12T14:00:00Z"
schema_version: 2026_11_12_000001
models:
  - MediaTarget
  - MediaAsset
  - MediaAssetChunk
  - MediaAssetEvent
  - MediaAssetVersion
  - DailyActivityReport
  - PanoramicRun
  - PanoramicObservation
  - Ahoy::Visit
  - Ahoy::Event
state_machine:
  gem: aasm
  column: status
  initial: pending
  states: [staged, hydrating, pending, enriching, enriched, publishing, processing, uploaded, processed, failed, blocked, duplicate, canceled]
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
    [*] --> staged: Mobile / Desktop Drop
    [*] --> pending: Direct Ingress
    staged --> hydrating: Operator Promote
    pending --> hydrating: Hydration Guard
    hydrating --> pending: Verified Size & ffprobe
    hydrating --> duplicate: Matching SHA-256 Digest
    hydrating --> blocked: Legacy Unverified Identity
    pending --> processing: Enrich Lane Claim
    processing --> enriched: ztranscribe STT + Metadata + Vectors
    processing --> blocked: Human Title Review Hold
    enriched --> publishing: Publish Dispatch (Quota Available)
    publishing --> enriched: Quota Exhausted / Cooldown Deferral
    publishing --> uploaded: Resumable Video Upload Complete
    uploaded --> processed: Captions + Playlist + Archive + Site Sync
    processing --> failed: Unrecoverable Enrich Error
    publishing --> failed: Unrecoverable Publish / Ambiguous Session Error
    blocked --> enriched: Title Approved
    failed --> enriched: Resumable Upload / Enriched Retry (mp retry)
    failed --> hydrating: Source Recovery (mp retry / mp inventory retry)
    processed --> [*]
    duplicate --> [*]
    canceled --> [*]
```
