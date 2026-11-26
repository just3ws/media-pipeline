# YouTube Cache and Sovereign Datalake Plan

## 1. Objective

Build a two-tier YouTube read-through cache and durable PostgreSQL datalake in `media-pipeline` so that:

1. Channel-wide remote YouTube state (videos, statistics, privacy, language metadata, and ordered playlist memberships) is captured locally in ~25 API units per full sync (0.25% of the 10,000-unit daily budget).
2. Cross-process reads hit `Rails.cache` (Solid Cache in production, plus PostgreSQL datalake rows across all environments) before touching the YouTube Data API.
3. Every pipeline write (`upload_video`, `update_video`, `add_playlist_item`, `delete_playlist_item`) writes through to the datalake immediately and invalidates stale cache entries.
4. Planning, coordination, drift detection, and multi-day quota budgeting run locally at **0 YouTube API units** via `PipelineInquiryService`, `bin/mp-inquire`, and `MediaPipelineMcpServer`.

## 2. Architectural Design

### Tier 1: Cross-Process Read-Through Cache

- Wrap `YoutubeClient#get_video`, `get_videos`, `get_playlists`, and `get_playlist_items` with `Rails.cache` (versioned `youtube:v1:` keys) alongside the per-instance `@video_cache`.
- Default TTLs: 60 minutes (`3600s`) for videos, 15 minutes (`900s`) for playlists and playlist items.
- Automatic cache invalidation on write (`update_video`, `add_playlist_item`, `delete_playlist_item`, `upload_caption`), plus a `force_refresh: true` escape hatch.

### Tier 2: Durable PostgreSQL Datalake (3 Tables)

#### `youtube_videos`

- `video_id` (string, unique, not null) and `media_asset_id` (bigint, nullable FK to `media_assets`).
- `channel_id`, `title`, `description`, `tags` (jsonb), `category_id`, `privacy_status`, `upload_status`, `default_language`, `default_audio_language`.
- `duration_seconds` (integer), `published_at` (datetime), `view_count`, `like_count`, `comment_count` (bigint, default 0).
- `playlist_ids` (jsonb, default `[]`), `etag` (string), `raw_payload` (jsonb, default `{}`), `synced_at` (datetime), `missing_on_youtube_at` (datetime).

#### `youtube_video_snapshots`

- `youtube_video_id` (bigint, not null FK to `youtube_videos`) and `captured_on` (date, not null, unique on `[youtube_video_id, captured_on]`).
- `privacy_status` (string), `view_count`, `like_count`, `comment_count` (bigint, default 0).
- `title_sha256`, `description_sha256` (string), `playlist_ids` (jsonb, default `[]`).

#### `youtube_playlists`

- `playlist_id` (string, unique, not null) and `media_target_id` (bigint, nullable FK to `media_targets`).
- `title`, `description`, `privacy_status` (string), `item_count` (integer, default 0).
- `video_ids` (jsonb, default `[]`, ordered), `etag` (string), `synced_at` (datetime).

## 3. Phased Delivery Plan

### Phase 1: Core Cache, Datalake Schema, Sync, and Write-Through

- Add migration creating `youtube_videos`, `youtube_video_snapshots`, and `youtube_playlists`.
- Add ActiveRecord models: `YoutubeVideo`, `YoutubeVideoSnapshot`, `YoutubePlaylist`.
- Add `YoutubeDatalakeSyncService` to batch-sync playlists and videos (~25 units/full sync), link local `MediaAsset` rows, upsert daily `YoutubeVideoSnapshot` records, support zero-cost write-through from `YoutubeClient`, and enforce a minimum quota reserve floor.
- Wire `Rails.cache` read-through and write-through invalidation/upsert in `YoutubeClient`.
- Expose `bin/mp-datalake` (`mp datalake sync|status|drift|plan`).

### Phase 2: Planning, Drift, and Coordination Inquiries (0 API Units)

- Add `YoutubePublishPlannerService` to compute a deterministic multi-day release schedule for `enriched` assets using remaining daily quota, `daily_budget`, `publish_unit_cost`, `daily_video_upload_limit`, round-robin series order, episode ordering, and superseded-episode detection.
- Add `datalake`, `drift`, and `plan` methods to `PipelineInquiryService`.
- Expose new MCP tools (`media_pipeline_datalake`, `media_pipeline_drift`, `media_pipeline_publish_plan`) and resources (`media-pipeline://datalake`, `media-pipeline://plan`).
- Expose `mp inquire datalake`, `mp inquire drift`, and `mp inquire plan` in `bin/mp-inquire` and `GET /api/datalake` + `GET /api/plan` in `ApiController`.

### Phase 3: Scheduled Sync, Taxonomy, and Cross-Repo Export (Complete)

- Added `YoutubeDatalakeSyncJob` to `config/recurring.yml` (daily at `02:15 CT`, right after the `02:00 CT` quota reset, spending ~25 units).
- Added `YoutubePlaylistTaxonomyService` (`bin/mp datalake taxonomy`, `media_pipeline_playlist_taxonomy` MCP tool, `GET /api/taxonomy`, and cockpit UI card) classifying all channel playlists into the 3 `MP-008` tiers with an approval-gated cleanup and privacy reconciliation plan.
- Added `bin/mp datalake export [--output PATH]` for zero-API-unit JSON snapshots consumed by `just3ws.github.io`, `phalanxduel/site`, and external agents.

## 4. MP-008 Post-Reset Runbook (After 02:00 CT)

1. Run `bin/mp datalake sync` (or wait for the `02:15 CT` `YoutubeDatalakeSyncJob`, ~25 API units).
2. Run `bin/mp datalake taxonomy` and `bin/mp datalake drift` (0 API units) to inspect the 3-tier classification, description drift, and member video privacy mismatches.
3. Review the approval-gated cleanup actions before running any `--apply` writes.

## 5. Verification Gates

- Deterministic RSpec specs for models, cache/write-through, sync service, publish planner, inquiry service, MCP server, HTTP API, and CLI.
- Full `bin/mp-lint` (12/12 gates, 0 RuboCop offenses, 0 Brakeman warnings, 0 em dashes).
- Incremental Conventional Commits after each verified milestone.
