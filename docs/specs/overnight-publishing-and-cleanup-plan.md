# Overnight Publishing and YouTube Cleanup Plan (Adaptive)

## 1. Purpose

Provide a durable, self-adapting multi-night execution plan that drains the active YouTube publishing backlog first while executing the `MP-008` and `The Sound Above` (`PLVcmLmfz2uyA`) playlist/privacy cleanup safely within the 10,000-unit daily YouTube Data API budget.

Rather than relying on static day-by-day counts that break when new videos arrive, retries occur, or manual YouTube Studio edits (Track A) happen, this plan recomputes each night's remaining work directly from PostgreSQL (`media_assets`, `youtube_videos`, `youtube_playlists`) and the live quota ledger.

## 2. Priority Invariants (Strict Order)

1. **Active Publishing Queue (Priority 1)**: `PublishDispatchJob` owns the daily quota budget (`501` units per captioned video, `19` videos/day max) until `enriched` ready-to-publish count reaches `0`.
2. **Daily Sovereign Datalake Sync (Priority 2)**: `YoutubeDatalakeSyncJob` runs daily at `02:15 CT` (`~25` API units, guarded by `min_reserve: 100`) to capture current remote playlists, ordered memberships, video privacy flags, view counts, and daily snapshots.
3. **Approval-Gated Cleanup and Privacy Reconciliation (Priority 3)**: `MP-008` and `The Sound Above` playlist moves/removals execute only from leftover daily quota (or after the publish queue drains) and only with explicit operator approval (`--apply`).
4. **Metadata and Description Hygiene (Priority 4)**: `bin/mp playlists --apply` description updates and retroactive metadata syncs run after higher priorities leave spare quota.

## 3. Night-Over-Night Adaptation Loop

Every morning after `02:15 CT` (at **0 API units**):

1. Inspect live queue, quota, and multi-day drain projection:

   ```bash
   bin/mp inquire overview
   bin/mp datalake plan
   ```

2. Inspect live remote truth captured by `YoutubeDatalakeSyncJob`:

   ```bash
   bin/mp datalake status
   bin/mp datalake taxonomy
   bin/mp datalake drift
   ```

3. Recompute remaining cleanup work dynamically:
   - Any manual YouTube Studio change (Track A) made the previous day is automatically reflected in `youtube_playlists` and `youtube_videos` after `02:15 CT`, shrinking the remaining Track B work automatically.
   - Any new recording promoted to `enriched` automatically enters Priority 1 (`bin/mp datalake plan`) and pushes bulk cleanup back by the exact unit delta without manual replanning.
4. Allocate only spare quota (`remaining_units - 200` safety buffer) to approved Track B cleanup batches:
   - If `ready_to_publish >= 19`: reserve overnight quota for publishing; use only the ~`456u` morning spare pocket for small single-item moves (`102u` each) or keep as retry margin.
   - If `ready_to_publish < 19`: after overnight publishes finish, spend remaining daily quota (`remaining_units - 200`) on the next uncompleted cleanup wave in order: `P3b` -> `P3a` -> `P3d` -> approved `P3c` -> chunked `P4` removals (`51u` each).

## 4. Idempotency and Resume Guarantees

- **Publishing**: `PublishMediaAssetJob` uses resumable upload session URLs, `captions_uploaded` event guards, and `playlist_contains_video?` checks so interrupted uploads never duplicate remote videos or caption tracks.
- **Ephemerality**: `YoutubeClient#set_video_privacy` short-circuits at `0` write units when remote privacy already matches, and `EphemeralityService.reconcile!` pre-warms video status in 1 batched `get_videos` call (`~2` units/sweep instead of `1,000+`).
- **Quota 403 Protection**: `YoutubeClient#make_request` records cooldown immediately on HTTP 403 quota responses, and `EphemeralitySweepJob` / `YoutubeDatalakeSyncJob` skip when `remaining_units` is exhausted or below reserve.
- **Playlist Cleanup (`mp playlists`)**: Dry-run is default. Every `move` or `remove` inspects current playlist membership before writing, so partial batches can be safely re-run across multiple nights until zero items remain.

## 5. Mandatory Guardrails Before Cleanup Applies

1. **No `P3c` (`ramblin-amblin`) move without ephemerality decision**: Oct 2026 Ramblin' & Amblin' videos are older than the 3-day rolling horizon. Moving them into `PLNtb969T2-l0` without marking intended public videos `evergreen: true` will cause `EphemeralitySweepJob` to vault them to `PLYCKmHMYvC7s` (`150u` wasted per video). Route retired/private ones straight to `PLYCKmHMYvC7s` or mark public keepers `evergreen: true` first.
2. **Resolve duplicate candidates before moving**: Confirm `#252/#175`, `#253/#178`, and `#255` before applying `P3c`.
3. **Preserve 16 non-public privacy decisions**: Record final visibility (`public`, `unlisted`, `private`, `deleted`) in the cleanup checklist, apply in Studio (0 API units) or approved CLI, and reconcile via `bin/mp datalake sync` + `bin/mp reconcile videos --youtube`.
4. **Superseded episodes (`20` flagged in `bin/mp datalake plan`)**: Review old vs refreshed `phalanx-duel` uploads after Day +3 drains before unlisting or archiving superseded video IDs.

## 6. Baseline Schedule Snapshot (as of 2026-11-26 22:35 CT)

- **Night 1 (`2026-11-27`)**: `19` publishes (`12` Phalanx Duel + `7` Ramblin' & Amblin', `9,519u`) + `02:15 CT` `YoutubeDatalakeSyncJob` (`~25u`). Spare: `~456u`.
- **Night 2 (`2026-11-28`)**: `19` Phalanx Duel publishes (`9,519u`) + `02:15 CT` datalake sync (`~25u`). Spare: `~456u`.
- **Night 3 (`2026-11-29`)**: Final `4` Phalanx Duel publishes (`2,004u`, queue reaches `0`) + `02:15 CT` datalake sync (`~25u`) + Cleanup Wave 1 (`~7,770u` spare for `P3` moves + first ~`88` `P4` removals).
- **Night 4 (`2026-11-30`)**: Remaining ~`117` `P4` removals (`~5,967u`) + `bin/mp playlists --apply` description sync + final `bin/mp datalake sync` (`~25u`) and catalog reconciliation.
